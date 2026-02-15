import SwiftUI
import WebKit
import Combine
import UIKit
import UniformTypeIdentifiers
#if canImport(FoundationModels)
import FoundationModels
#endif


import Foundation

struct Command: Identifiable, Equatable {
    let id = UUID()
    let trigger: String
    let description: String
    let action: () -> Void

    static func == (lhs: Command, rhs: Command) -> Bool {
        lhs.id == rhs.id
    }
}

enum ChatRole: String, Codable {
    case user
    case assistant
}

struct ChatMessage: Identifiable, Equatable, Codable {
    let id: UUID
    let role: ChatRole
    let text: String
    let date: Date

    init(id: UUID = UUID(), role: ChatRole, text: String, date: Date = Date()) {
        self.id = id
        self.role = role
        self.text = text
        self.date = date
    }
}

enum TabState: String, Codable {
    case active
    case warm      
    case cold      
    case discarded 
}


struct BrowserTab: Identifiable, Equatable, Codable {
    let id: UUID
    var title: String
    var url: URL
    var favicon: String?
    var isLoading: Bool = false

    
    var isPinned: Bool = false
    var isFavorite: Bool = false
    var lastVisited: Date = Date()
    var state: TabState = .cold

    init(
        id: UUID = UUID(),
        title: String,
        url: URL,
        favicon: String?,
        isLoading: Bool = false,
        isPinned: Bool = false,
        isFavorite: Bool = false,
        lastVisited: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.url = url
        self.favicon = favicon
        self.isLoading = isLoading
        self.isPinned = isPinned
        self.isFavorite = isFavorite
        self.lastVisited = lastVisited
    }
}

struct TabFolder: Identifiable, Equatable, Codable {
    let id: UUID
    var name: String
    var tabIds: [UUID]
    var isCollapsed: Bool
    var accentHex: String

    init(
        id: UUID = UUID(),
        name: String,
        tabIds: [UUID] = [],
        isCollapsed: Bool = false,
        accentHex: String = "#6B7280"
    ) {
        self.id = id
        self.name = name
        self.tabIds = tabIds
        self.isCollapsed = isCollapsed
        self.accentHex = accentHex
    }
}

struct Space: Identifiable, Equatable, Codable {
    let id: UUID
    var name: String
    var icon: String              
    var accentHex: String         
    var tabs: [BrowserTab]
    var folders: [TabFolder]
    var activeTabId: UUID?

    init(
        id: UUID = UUID(),
        name: String,
        icon: String = "square.stack.3d.up",
        accentHex: String = "#3B82F6",
        tabs: [BrowserTab] = [],
        folders: [TabFolder] = [],
        activeTabId: UUID? = nil
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.accentHex = accentHex
        self.tabs = tabs
        self.folders = folders
        self.activeTabId = activeTabId
    }
}

enum BrowserStorage {
    static let spacesKey = "savedSpaces_v1"
    static let activeSpaceKey = "activeSpaceId_v1"

    static func save(spaces: [Space], activeSpaceId: UUID) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        if let data = try? encoder.encode(spaces) {
            UserDefaults.standard.set(data, forKey: spacesKey)
            UserDefaults.standard.set(activeSpaceId.uuidString, forKey: activeSpaceKey)
        }
    }

    static func load() -> (spaces: [Space], activeSpaceId: UUID?) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        guard
            let data = UserDefaults.standard.data(forKey: spacesKey),
            let spaces = try? decoder.decode([Space].self, from: data)
        else { return ([], nil) }

        let activeId = UserDefaults.standard
            .string(forKey: activeSpaceKey)
            .flatMap { UUID(uuidString: $0) }

        return (spaces, activeId)
    }
}

enum SearchEngine: String, CaseIterable, Codable {
    case google = "Google"
    case duckDuckGo = "DuckDuckGo"
    case bing = "Bing"

    var urlPrefix: String {
        switch self {
        case .google: return "https:
        case .duckDuckGo: return "https:
        case .bing: return "https:
        }
    }
}

enum AdBlockLevel: String, CaseIterable, Codable {
    case off = "Off"
    case basic = "Basic"       
    case balanced = "Balanced" 
    case extreme = "Extreme"   
}




struct OmniboxView: View {
    @ObservedObject var vm: BrowserViewModel
    @FocusState private var isFocused: Bool
    @State private var selectedIndex = 0
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea().onTapGesture {
                vm.isOmniboxVisible = false
            }
            
            Group {
                if #available(iOS 18.0, macOS 15.0, *) {
                    GlassEffectContainer(spacing: 14) {
                        omniboxContent
                    }
                } else {
                    omniboxContent
                }
            }
            .frame(width: 640)
            .haloGlass(
                cornerRadius: 20,
                tint: (vm.activeSpace?.themeColor ?? .blue).opacity(0.35),
                isInteractive: true
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(Color.white.opacity(0.12))
            )
            .shadow(color: Color.black.opacity(0.35), radius: 24, x: 0, y: 12)
        }
        .onAppear {
            isFocused = true
            selectedIndex = 0
        }
        .onChange(of: vm.omniboxSuggestions.count) { _ in
            if selectedIndex >= vm.omniboxSuggestions.count {
                selectedIndex = max(0, vm.omniboxSuggestions.count - 1)
            }
        }
    }

    private var omniboxContent: some View {
        VStack(spacing: 0) {
            
            HStack(spacing: 12) {
                
                HStack(spacing: 6) {
                    Image(systemName: vm.omniboxContext.icon)
                    Text(vm.omniboxContext.name)
                }
                .font(.caption2.bold())
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.12))
                .cornerRadius(6)
                
                TextField("Search, enter URL, or type a command", text: $vm.omniboxText)
                    .font(.title3)
                    .focused($isFocused)
                    .textFieldStyle(.plain)
                    .onSubmit {
                        submitSelection()
                    }
                    .onChange(of: vm.omniboxText) { _ in
                        selectedIndex = 0
                        vm.fetchGoogleSuggestions(for: vm.omniboxText)
                    }
                    .onAppear {
                        isFocused = true
                    }
            }
            .padding(20)
            .background(Color.black.opacity(0.12))
            
            if vm.omniboxSuggestions.isEmpty {
                HStack(spacing: 16) {
                    Label("⌘T new tab", systemImage: "plus.square.on.square")
                    Label("⌘L / ⌘K edit address", systemImage: "command")
                }
                .font(.caption)
                .foregroundColor(.white.opacity(0.65))
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
            
            
            if !vm.omniboxSuggestions.isEmpty {
                Divider().background(Color.white.opacity(0.12))

                let trimmedInput = vm.omniboxText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmedInput.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "return")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Enter searches:")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.75))
                        Text(trimmedInput)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.06))
                }
                
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(vm.omniboxSuggestions.enumerated()), id: \.offset) { index, suggestion in
                            if let command = suggestion as? Command {
                                CommandSuggestionRow(
                                    command: command,
                                    isSelected: index == selectedIndex,
                                    input: vm.omniboxText.lowercased()
                                )
                                .onTapGesture {
                                    activateSuggestion(suggestion)
                                }
                            } else if let tuple = suggestion as? (String, String, String, String) {
                                SuggestionRow(
                                    icon: tuple.2,
                                    title: tuple.0,
                                    subtitle: tuple.1,
                                    isSelected: index == selectedIndex,
                                    type: tuple.3
                                )
                                .onTapGesture {
                                    activateSuggestion(suggestion)
                                }
                            }
                        }
                    }
                }
                .frame(maxHeight: min(CGFloat(vm.omniboxSuggestions.count) * 65, 320))
                .background(Color.black.opacity(0.08))
            }
        }
    }
    
    private func submitSelection() {
        if let first = vm.omniboxSuggestions.first {
            activateSuggestion(first)
        } else {
            vm.processOmniboxInput()
        }
        selectedIndex = 0
    }
    
    private func activateSuggestion(_ suggestion: Any) {
        if let command = suggestion as? Command {
            command.action()
            vm.isOmniboxVisible = false
            vm.omniboxText = ""
            return
        }
        if let tuple = suggestion as? (String, String, String, String) {
            handleSuggestionAction(suggestion: tuple)
        }
    }
    
    private func handleSuggestionAction(suggestion: (String, String, String, String)) {
        let currentInput = vm.omniboxText.trimmingCharacters(in: .whitespacesAndNewlines)
        switch suggestion.3 {
        case "shortcut":
            vm.omniboxText = currentInput
            vm.processOmniboxInput()
        case "tab":
            print("Switching to tab: \(suggestion.0)")
        case "site", "nav":
            let target = suggestion.1.isEmpty ? suggestion.0 : suggestion.1
            vm.omniboxText = target
            vm.processOmniboxInput()
        case "google_suggestion":
            vm.omniboxText = suggestion.0
            vm.processOmniboxInput()
        case "google_search", "search":
            vm.omniboxText = currentInput
            vm.processOmniboxInput()
        default:
            vm.processOmniboxInput()
        }
    }
}


struct CommandSuggestionRow: View {
    let command: Command
    let isSelected: Bool
    let input: String
    
    var body: some View {
        HStack(spacing: 15) {
            Image(systemName: "command")
                .frame(width: 24)
                .foregroundColor(.purple)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(command.trigger)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white)
                
                Text(command.description)
                    .font(.system(size: 13))
                    .foregroundColor(.gray)
            }
            
            Spacer()
            
            
            if input.count > 0 && command.trigger.lowercased().hasPrefix(input) {
                Text("command")
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.purple.opacity(0.2))
                    .cornerRadius(4)
                    .foregroundColor(.purple)
            }
        }
        .padding()
        .background(isSelected ? Color.white.opacity(0.1) : Color.clear)
        
        
    }
}


struct SuggestionRow: View {
    let icon: String
    let title: String
    let subtitle: String
    let isSelected: Bool
    let type: String
    
    var body: some View {
        HStack(spacing: 15) {
            Image(systemName: iconForType(type))
                .frame(width: 24)
                .foregroundColor(colorForType(type))
            
            VStack(alignment: .leading) {
                Text(title)
                    .foregroundColor(.white)
                    .font(.system(size: 15, weight: .medium))
                Text(subtitle)
                    .foregroundColor(.gray)
                    .font(.system(size: 13))
            }
            Spacer()
        }
        .padding()
        .background(isSelected ? Color.white.opacity(0.1) : Color.clear)
        .hoverEffect(.highlight)
    }
    
    private func iconForType(_ type: String) -> String {
        switch type {
        case "shortcut": return "bolt.fill"
        case "tab": return "arrow.right.square"
        case "site": return "globe"
        default: return "magnifyingglass"
        }
    }
    
    private func colorForType(_ type: String) -> Color {
        switch type {
        case "shortcut": return .orange
        case "tab": return .green
        case "site": return .blue
        default: return .blue
        }
    }
}

class TabNavigationDelegate: NSObject, WKNavigationDelegate {
    let tabId: UUID
    weak var viewModel: BrowserViewModel?
    
    init(tabId: UUID, viewModel: BrowserViewModel) {
        self.tabId = tabId
        self.viewModel = viewModel
    }
    
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        
        if let url = webView.url {
            viewModel?.updateActiveTabURL(url)
        }
    }
    
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        
        if let title = webView.title {
            viewModel?.updateActiveTabTitle(title)
        }
        
        if let url = webView.url {
            viewModel?.updateFaviconURL(for: url)
        }
        
        
        if let session = viewModel?.tabSessions[tabId],
           session.webView.url == webView.url {
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                session.takeSnapshot { _ in
                    
                }
            }
        }
    }
    
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        print("Navigation failed for tab \(tabId): \(error)")
    }
    
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        print("Provisional navigation failed for tab \(tabId): \(error)")
    }
}

final class TabSession {
    let tabId: UUID
    let webView: WKWebView
    var lastAccess: Date = Date()
    var snapshot: UIImage? 
    
    init(tabId: UUID, configuration: WKWebViewConfiguration) {
        self.tabId = tabId
        self.webView = WKWebView(frame: .zero, configuration: configuration)
        self.webView.allowsBackForwardNavigationGestures = true
        self.webView.allowsLinkPreview = true
    }
    
    func takeSnapshot(completion: @escaping (UIImage?) -> Void) {
        let config = WKSnapshotConfiguration()
        config.rect = CGRect(x: 0, y: 0, width: 800, height: 600)
        
        webView.takeSnapshot(with: config) { image, error in
            DispatchQueue.main.async {
                self.snapshot = image
                completion(image)
            }
        }
    }
}


@MainActor
final class BrowserViewModel: ObservableObject {
    private enum SettingsKeys {
        static let closeTabsAfter = "CloseTabsAfter_v1"
        static let tabCacheLimitGB = "TabCacheLimitGB_v1"
        static let highRamStartupMode = "HighRamStartupMode_v1"
        static let urlSuggestionCache = "UrlSuggestionCache_v1"
        static let adBlockDisabledHosts = "AdBlockDisabledHosts_v1"
    }
    
    
    @Published var spaces: [Space] = []
    @Published var activeSpaceId: UUID = UUID()
    @Published var activeTabId: UUID = UUID()
    @Published var newTab: Bool = false
    
    
    @Published var omniboxText: String = ""
    @Published var isOmniboxVisible: Bool = false
    
    
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    
    
    @Published var showSettings: Bool = false
    @Published var isShowingSecurityStatus: Bool = false
    @Published var adBlockLevel: AdBlockLevel = .balanced {
        didSet {
            updateBlockingRules()
        }
    }
    @Published private var adBlockDisabledHosts: Set<String> = []
    
    
    @Published var defaultSearchEngine: SearchEngine = .google
    @Published var autoClosePolicy: String = "Never"
    @Published var selectedTheme: String = "System"
    @Published var customSearchShortcuts: [String: String] = ["@yt": "https:
    
    @Published var selectedAccentColor: String = "Blue"
    @Published var showThemeInCollapsedSidebar: Bool = true
    @Published var showCollapsedSidebarIndicator: Bool = true
    @Published var sidebarOnRightSide: Bool = false
    
    let accentColors: [String: Color] = [
        "Blue": .blue, "Purple": .purple, "Pink": .pink,
        "Red": .red, "Orange": .orange, "Yellow": .yellow,
        "Green": .green, "Teal": .teal, "Cyan": .cyan, "Indigo": .indigo
    ]
    
    @Published var activeWebView: WKWebView
    
    
    @Published var webView: WKWebView
    private var observers: [NSKeyValueObservation] = []
    private var faviconCache: [String: UIImage] = [:]
    
    @Published var selectedSuggestionIndex: Int = 0
    @Published var isSidebarExpanded: Bool = false
    @Published var isSidebarPinned: Bool = true
    @Published var closeTabsAfter: String = "1 Week" { 
        didSet {
            UserDefaults.standard.set(closeTabsAfter, forKey: SettingsKeys.closeTabsAfter)
        }
    }
    @Published var tabCacheLimitGB: Double = 1.5 {
        didSet {
            UserDefaults.standard.set(tabCacheLimitGB, forKey: SettingsKeys.tabCacheLimitGB)
            enforceMemoryLimit()
        }
    }
    @Published var highRamStartupMode: Bool = false {
        didSet {
            UserDefaults.standard.set(highRamStartupMode, forKey: SettingsKeys.highRamStartupMode)
            enforceMemoryLimit()
        }
    }
    
    @Published var availableCommands: [Command] = []
    @Published var commandSuggestions: [Command] = []
    
    @Published var googleSuggestions: [String] = []
    @Published private var urlSuggestionCache: [String: Int] = [:]
    private let maxSuggestionEntries = 200
    
    @Published var isShowingTLDR: Bool = false
    @Published var isShowingHelp: Bool = false 
    @Published var isShowingPageChat: Bool = false
    @Published var pageChatMessages: [ChatMessage] = []
    @Published var isPageChatProcessing: Bool = false
    
    private var googleTask: Task<Void, Never>?
#if canImport(FoundationModels)
    private lazy var summarySession = LanguageModelSession(
        instructions: "You summarize web pages. Respond with 5 concise bullet points, no preamble."
    )
    private lazy var pageChatSession = LanguageModelSession(
        instructions: "You answer questions about the provided page content. Respond in 2-5 sentences, no preamble, and only use details from the content."
    )
#endif

    var tabSessions: [UUID: TabSession] = [:]
    
    private let browserUserAgent =
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " +
    "AppleWebKit/605.1.15 (KHTML, like Gecko) " +
    "Version/17.0 Safari/605.1.15"
    
    
    init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.preferences.isElementFullscreenEnabled = true
        config.allowsAirPlayForMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        
        
        let initialWebView = WKWebView(frame: .zero, configuration: config)
        initialWebView.customUserAgent = browserUserAgent
        self.activeWebView = initialWebView
        self.webView = initialWebView

        if let savedClose = UserDefaults.standard.string(forKey: SettingsKeys.closeTabsAfter) {
            self.closeTabsAfter = savedClose
        }
        if let savedCache = UserDefaults.standard.object(forKey: SettingsKeys.tabCacheLimitGB) as? Double {
            self.tabCacheLimitGB = savedCache
        }
        if let savedHigh = UserDefaults.standard.object(forKey: SettingsKeys.highRamStartupMode) as? Bool {
            self.highRamStartupMode = savedHigh
        }
        if let data = UserDefaults.standard.data(forKey: SettingsKeys.urlSuggestionCache),
           let cache = try? JSONDecoder().decode([String: Int].self, from: data) {
            self.urlSuggestionCache = cache
        }
        if let data = UserDefaults.standard.data(forKey: SettingsKeys.adBlockDisabledHosts),
           let hosts = try? JSONDecoder().decode(Set<String>.self, from: data) {
            self.adBlockDisabledHosts = hosts
        }
        
        let loaded = BrowserStorage.load()
        
        if loaded.spaces.isEmpty {
            
            let homeTab = BrowserTab(
                title: "BBC - Home",
                url: URL(string: "https:
                favicon: "b.square.fill"
            )
            let home = Space(
                name: "Home",
                icon: "house.fill",
                accentHex: "#3B82F6",
                tabs: [homeTab],
                activeTabId: homeTab.id
            )
            
            let work = Space(
                name: "Work",
                icon: "briefcase.fill",
                accentHex: "#10B981",
                tabs: [],
                activeTabId: nil
            )
            let research = Space(
                name: "Research",
                icon: "book.fill",
                accentHex: "#8B5CF6",
                tabs: [],
                activeTabId: nil
            )
            
            self.spaces = [home, work, research]
            self.activeSpaceId = home.id
            self.activeTabId = homeTab.id
            
            
            self.setupCommands()
            
            
            self.updateBlockingRules()
            NotificationCenter.default.addObserver(
                forName: NSNotification.Name("AdBlockRulesUpdated"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.applyBlocklists()
                self?.activeWebView.reload()
            }
            
            
            self.applyBlocklists()
            
            
            if ContentBlockerManager.shared.lastUpdated == nil {
                ContentBlockerManager.shared.updateLists()
            }
            
            
            let activeTab = homeTab
            let session = self.getOrCreateSession(for: activeTab)
            
            
            self.activeWebView = session.webView
            self.setupWebViewObservers(for: session.webView)
            
            
            self.loadActiveUrl()
            
            
            self.persist()
        } else {
            
            self.spaces = loaded.spaces
            self.activeSpaceId = loaded.activeSpaceId ?? loaded.spaces.first!.id
            
            
            guard let space = spaces.first(where: { $0.id == activeSpaceId }) else {
                
                self.spaces = [Space(name: "Home", icon: "house.fill", accentHex: "#3B82F6")]
                self.activeSpaceId = self.spaces.first!.id
                
                self.activeTabId = UUID()
                self.persist()
                return
            }
            
            
            if !space.tabs.isEmpty {
                
                self.activeTabId = space.activeTabId ?? space.tabs.first!.id
            } else {
                
                self.activeTabId = UUID()
            }
            
            
            self.setupCommands()
            
            
            self.updateBlockingRules()
            NotificationCenter.default.addObserver(
                forName: NSNotification.Name("AdBlockRulesUpdated"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.applyBlocklists()
                self?.activeWebView.reload()
            }
            
            
            self.applyBlocklists()
            
            
            if ContentBlockerManager.shared.lastUpdated == nil {
                ContentBlockerManager.shared.updateLists()
            }
            
            
            if !space.tabs.isEmpty {
                guard let activeTab = space.tabs.first(where: { $0.id == activeTabId }) ?? space.tabs.first else {
                    
                    self.activeTabId = UUID()
                    return
                }
                
                
                let session = self.getOrCreateSession(for: activeTab)
                
                
                self.activeWebView = session.webView
                self.setupWebViewObservers(for: session.webView)
                
                
                if session.webView.url != activeTab.url {
                    self.loadActiveUrl()
                }
                
                
                if let si = self.activeSpaceIndex,
                   let ti = self.spaces[si].tabs.firstIndex(where: { $0.id == self.activeTabId }) {
                    self.spaces[si].tabs[ti].state = .active
                }
            } else {
                
                let emptyConfig = WKWebViewConfiguration()
                let emptyWebView = WKWebView(frame: .zero, configuration: emptyConfig)
                self.activeWebView = emptyWebView
                self.setupWebViewObservers(for: emptyWebView)
            }
        }
        
        
        Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.enforceMemoryLimit()
                self?.cleanupTidyTabs()
            }
        }
        
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.preloadAdjacentTabs()
        }
    }
    
    func extractReadableContent(completion: @escaping (String) -> Void) {
        let readabilityScript = """
    
    (function() {
        function extractMainContent() {
            
            const parser = new DOMParser();
            const doc = parser.parseFromString(document.documentElement.outerHTML, 'text/html');

            
            const unwantedSelectors = [
                'script', 'style', 'nav', 'header', 'footer',
                '.ad', '.advertisement', '.sidebar', '.modal',
                '.popup', '.cookie-consent', '.newsletter'
            ];
            
            unwantedSelectors.forEach(selector => {
                doc.querySelectorAll(selector).forEach(el => el.remove());
            });
            
            
            const paragraphs = Array.from(doc.querySelectorAll('p, div, article, section'));
            let bestCandidate = null;
            let bestScore = 0;
            
            paragraphs.forEach(p => {
                const text = p.innerText || p.textContent || '';
                const textLength = text.trim().length;
                
                if (textLength < 100) return; 
                
                
                const linkCount = p.querySelectorAll('a').length;
                const linkDensity = linkCount / (textLength / 100);
                const score = textLength - (linkDensity * 10);
                
                if (score > bestScore) {
                    bestScore = score;
                    bestCandidate = p;
                }
            });
            
            return bestCandidate ? bestCandidate.innerText : (doc.body ? doc.body.innerText : document.body.innerText);
        }
        
        return extractMainContent();
    })();
    """
        
        activeWebView.evaluateJavaScript(readabilityScript) { result, error in
            if let error = error {
                print("Failed to extract readable content: \(error)")
                
                self.extractWebsiteContent(completion: completion)
                return
            }
            
            if let text = result as? String, !text.isEmpty {
                completion(self.cleanExtractedText(text))
            } else {
                self.extractWebsiteContent(completion: completion)
            }
        }
    }
    
    
    func extractWebsiteContent(completion: @escaping (String) -> Void) {
        
        let extractScript = """
    (function() {
        
        function getTextNodes(node) {
            let textNodes = [];
            if (node.nodeType === Node.TEXT_NODE) {
                
                if (node.textContent.trim().length > 0) {
                    textNodes.push(node.textContent.trim());
                }
            } else {
                for (let child of node.childNodes) {
                    textNodes = textNodes.concat(getTextNodes(child));
                }
            }
            return textNodes;
        }
        
        
        let allTextNodes = getTextNodes(document.body);
        let fullText = allTextNodes.join('\\n\\n');
        
        
        let articleContent = '';
        let article = document.querySelector('article');
        if (article) {
            articleContent = article.innerText;
        } else {
            
            let contentSelectors = [
                'main', '.post-content', '.entry-content', 
                '.article-content', '#content', '.content',
                '.post-body', '.article-body', '#article'
            ];
            
            for (let selector of contentSelectors) {
                let element = document.querySelector(selector);
                if (element && element.innerText.length > 100) {
                    articleContent = element.innerText;
                    break;
                }
            }
        }
        
        
        if (articleContent && articleContent.length > fullText.length * 0.3) {
            return articleContent;
        }
        return fullText;
    })();
    """
        
        activeWebView.evaluateJavaScript(extractScript) { result, error in
            if let error = error {
                print("Failed to extract content: \(error)")
                completion("Failed to extract content from this page.")
                return
            }
            
            if let text = result as? String, !text.isEmpty {
                
                let cleanedText = self.cleanExtractedText(text)
                completion(cleanedText)
            } else {
                completion("No text content could be extracted from this page.")
            }
        }
    }
    
    private func cleanExtractedText(_ text: String) -> String {
        
        var cleaned = text
        
        
        cleaned = cleaned.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
        
        
        cleaned = cleaned.replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression)
        
        
        let lines = cleaned.components(separatedBy: .newlines)
        cleaned = lines.map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        
        return cleaned
    }
    
    
    private func summarizeCurrentPage() {
        
        isShowingTLDR = true
        
        isOmniboxVisible = false
    }
    
    
    private func showHelpPage() {
        isShowingHelp = true
        isOmniboxVisible = false
    }

    private func showPageChat() {
        isShowingPageChat = true
        isOmniboxVisible = false
    }
    
    enum SummaryError: LocalizedError {
        case emptyContent
        case unsupportedLanguage
        case failedResponse
        
        var errorDescription: String? {
            switch self {
            case .emptyContent:
                return "No readable content was found on this page."
            case .unsupportedLanguage:
                return "This page appears to use a language that the on-device model doesn't support."
            case .failedResponse:
                return "Could not generate a summary for this page."
            }
        }
    }
    
    func generateSummary(from content: String) async throws -> String {
        let cleaned = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { throw SummaryError.emptyContent }
        
        let clipped = String(cleaned.prefix(6_000))
#if canImport(FoundationModels)
        if #available(iOS 18.0, macOS 15.0, *) {
            do {
                let prompt = """
                Summarize the following page content in 5 concise bullet points. Keep it under 80 words.
                
                Content:
                \(clipped)
                """
                let response = try await summarySession.respond(to: prompt)
                let result = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                if result.isEmpty {
                    throw SummaryError.failedResponse
                }
                return result
            } catch let error as LanguageModelSession.GenerationError {
                switch error {
                case .unsupportedLanguageOrLocale(_):
                    throw SummaryError.unsupportedLanguage
                default:
                    break
                }
            } catch {
                
            }
        }
#endif
        let fallback = simpleSummary(from: clipped)
        if fallback.isEmpty {
            throw SummaryError.failedResponse
        }
        return fallback
    }

    enum PageChatError: LocalizedError {
        case emptyContent
        case failedResponse

        var errorDescription: String? {
            switch self {
            case .emptyContent:
                return "No readable content was found on this page."
            case .failedResponse:
                return "Could not answer based on the current page."
            }
        }
    }

    func sendPageChatMessage(_ message: String) async {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        pageChatMessages.append(ChatMessage(role: .user, text: trimmed))
        isPageChatProcessing = true
        defer { isPageChatProcessing = false }

        let content = await fetchReadableContent()
        if content.isEmpty || content.contains("Failed to extract") {
            pageChatMessages.append(ChatMessage(role: .assistant, text: PageChatError.emptyContent.localizedDescription))
            return
        }

        do {
            let answer = try await generatePageAnswer(question: trimmed, content: content)
            pageChatMessages.append(ChatMessage(role: .assistant, text: answer))
        } catch {
            pageChatMessages.append(ChatMessage(role: .assistant, text: error.localizedDescription))
        }
    }

    private func fetchReadableContent() async -> String {
        await withCheckedContinuation { continuation in
            extractReadableContent { content in
                continuation.resume(returning: content)
            }
        }
    }

    private func generatePageAnswer(question: String, content: String) async throws -> String {
        let cleaned = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { throw PageChatError.emptyContent }
        let clipped = String(cleaned.prefix(6_000))
#if canImport(FoundationModels)
        if #available(iOS 18.0, macOS 15.0, *) {
            do {
                let prompt = """
                Use only the page content below to answer the user's question.

                Question:
                \(question)

                Page Content:
                \(clipped)
                """
                let response = try await pageChatSession.respond(to: prompt)
                let result = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                if result.isEmpty {
                    throw PageChatError.failedResponse
                }
                return result
            } catch {
                
            }
        }
#endif
        let fallback = simpleAnswer(from: clipped, question: question)
        if fallback.isEmpty {
            throw PageChatError.failedResponse
        }
        return fallback
    }

    private func simpleAnswer(from content: String, question: String) -> String {
        let keywords = question
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count > 3 }
        let sentences = content.components(separatedBy: ". ")
        let matches = sentences.filter { sentence in
            let lower = sentence.lowercased()
            return keywords.contains { lower.contains($0) }
        }
        let clipped = matches.prefix(3).joined(separator: ". ")
        return clipped.isEmpty ? "" : clipped + "."
    }
    
    private func simpleSummary(from content: String) -> String {
        let sentences = content.components(separatedBy: ". ")
        let importantSentences = sentences
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count > 20 && $0.count < 200 }
            .prefix(5)
        guard !importantSentences.isEmpty else { return "" }
        return importantSentences.joined(separator: ". ") + "."
    }
    
    
    
    var omniboxSuggestions: [Any] {
        let input = omniboxText.lowercased().trimmingCharacters(in: .whitespaces)
        if input.isEmpty { return [] }
        
        var results: [Any] = []
        
        
        let matchingCommands = availableCommands.filter { command in
            command.trigger.lowercased().hasPrefix(input) ||
            command.description.lowercased().contains(input)
        }
        results.append(contentsOf: matchingCommands)

        
        let frequentMatches = frequentSites(matching: input)
        for host in frequentMatches {
            results.append((
                title: host,
                subtitle: "Frequent site",
                icon: "clock",
                action: "nav"
            ))
        }
        
        let shortcut = resolveSearchShortcut(from: omniboxText)
        if let shortcut {
            let context = shortcutContext(for: shortcut.key)
            let subtitle = shortcut.query.isEmpty ? "Press Enter to search" : shortcut.query
            results.append((
                title: "Search \(context.name)",
                subtitle: subtitle,
                icon: context.icon,
                action: "shortcut"
            ))
        } else {
            if defaultSearchEngine == .google {
                results.append((
                    title: "Search Google for \"\(input)\"",
                    subtitle: "Your query",
                    icon: "magnifyingglass",
                    action: "google_search"
                ))
            } else {
                let context = omniboxContext
                results.append((
                    title: "Search \(context.name)",
                    subtitle: input,
                    icon: context.icon,
                    action: "search"
                ))
            }

            
            if defaultSearchEngine == .google && input.count >= 2 && !input.contains(".") {
                for suggestion in googleSuggestions.prefix(3) {
                    results.append((
                        title: suggestion,
                        subtitle: "Google Suggestion",
                        icon: "sparkle.magnifyingglass",
                        action: "google_suggestion"
                    ))
                }
            }
        }
        
        
        if !input.contains(" ") && input.contains(".") {
            results.append((
                title: "Open Website",
                subtitle: input.hasPrefix("http") ? input : "https:
                icon: "safari",
                action: "nav"
            ))
        }
        
        
        let quickLinks = ["apple.com", "github.com", "twitter.com"]
        for link in quickLinks where link.contains(input.lowercased()) {
            results.append((title: "Quick Link", subtitle: link, icon: "link", action: "nav"))
        }
        
        
        let commonSites = [
            ("Google", "google.com"),
            ("YouTube", "youtube.com"),
            ("GitHub", "github.com"),
            ("Wikipedia", "wikipedia.org")
        ]
        
        for (name, domain) in commonSites where domain.contains(input) {
            results.append(("Visit \(name)", "https:
        }
        
        return Array(results.prefix(8))
    }
    
    
    func fetchGoogleSuggestions(for query: String) {
        
        googleTask?.cancel()
        
        
        if query.count < 2 {
            googleSuggestions = []
            return
        }

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("@") || resolveSearchShortcut(from: trimmed) != nil {
            googleSuggestions = []
            return
        }
        
        
        if query.contains(".") && !query.contains(" ") {
            googleSuggestions = []
            return
        }
        
        googleTask = Task {
            
            try? await Task.sleep(nanoseconds: 200_000_000) 
            
            guard !Task.isCancelled else { return }
            
            do {
                let suggestions = try await getGoogleSuggestions(for: query)
                
                await MainActor.run {
                    if !Task.isCancelled {
                        self.googleSuggestions = suggestions
                    }
                }
            } catch {
                print("Failed to fetch suggestions: \(error)")
            }
        }
    }
    
    private func getGoogleSuggestions(for query: String) async throws -> [String] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https:
            return []
        }
        
        let (data, _) = try await URLSession.shared.data(from: url)
        
        
        if let json = try JSONSerialization.jsonObject(with: data) as? [Any],
           json.count > 1,
           let suggestions = json[1] as? [String] {
            return suggestions
        }
        
        return []
    }
    
    
    private func setupCommands() {
        availableCommands = [
            Command(trigger: "help", description: "Show browser help") { [weak self] in
                self?.showHelpPage()
            },
            Command(trigger: "tldr", description: "Summarize current page") { [weak self] in
                self?.summarizeCurrentPage()
            },
            Command(trigger: "chat", description: "Chat with the current page") { [weak self] in
                self?.showPageChat()
            },
            Command(trigger: "clear", description: "Clear browser data") { [weak self] in
                self?.showClearDataDialog()
            },
            Command(trigger: "bookmarks", description: "Show bookmarks") { [weak self] in
                self?.showBookmarks()
            },
            Command(trigger: "new", description: "Open new tab") { [weak self] in
                self?.addNewTab()
            },
            Command(trigger: "incognito", description: "Open private window") { [weak self] in
                self?.openPrivateWindow()
            },
            Command(trigger: "history", description: "Show browsing history") { [weak self] in
                self?.showHistory()
            },
            Command(trigger: "downloads", description: "Show downloads") { [weak self] in
                self?.openDownloads()
            },
            Command(trigger: "settings", description: "Open settings") { [weak self] in
                self?.showSettings = true
            },
            Command(trigger: "dark", description: "Toggle dark mode") { [weak self] in
                self?.toggleDarkMode()
            }
        ]
    }
    
    private func showClearDataDialog() {
        
        print("Showing clear data dialog...")
    }
    
    private func showBookmarks() {
        print("Showing bookmarks...")
        
    }
    
    private func openPrivateWindow() {
        print("Opening private window...")
        
    }
    
    private func showHistory() {
        print("Showing history...")
        
    }
    
    private func toggleDarkMode() {
        print("Toggling dark mode...")
        
    }
    
    private func openDownloads() {
        print("Opening folder..")
    }
    
    
    func enforceMemoryLimit() {
        
        let sortedSessions = tabSessions.values.sorted { $0.lastAccess < $1.lastAccess }
        
        
        
        let multiplier = highRamStartupMode ? 1.5 : 1.0
        let warmLimit = (tabCacheLimitGB * 1024) / 250
        let maxWarmTabs = max(1, Int(warmLimit * multiplier))
        
        if sortedSessions.count > maxWarmTabs {
            let excessCount = sortedSessions.count - maxWarmTabs
            let sessionsToKill = sortedSessions.prefix(excessCount)
            
            for session in sessionsToKill {
                
                if session.tabId != activeTabId {
                    purgeTab(id: session.tabId)
                }
            }
        }
    }
    
    func purgeTab(id: UUID) {
        guard let session = tabSessions[id] else { return }
        
        print("🗑️ Purging tab: \(id)")
        
        
        WebViewContainerManager.shared.removeFromContainer(session.webView)
        
        
        session.webView.stopLoading()
        session.webView.navigationDelegate = nil
        
        
        tabSessions.removeValue(forKey: id)
        
        
        if let si = activeSpaceIndex,
           let ti = spaces[si].tabs.firstIndex(where: { $0.id == id }) {
            spaces[si].tabs[ti].state = .cold
        }
    }
    
    
    func preloadAdjacentTabs() {
        guard let si = activeSpaceIndex else { return }
        
        
        guard let currentIndex = spaces[si].tabs.firstIndex(where: { $0.id == activeTabId }) else { return }
        
        
        let indicesToPreload = [currentIndex - 1, currentIndex + 1].filter { $0 >= 0 && $0 < spaces[si].tabs.count }
        
        for index in indicesToPreload {
            let tab = spaces[si].tabs[index]
            
            _ = getOrCreateSession(for: tab)
        }
    }
    
    private func makeWebView() -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        
        let wv = WKWebView(frame: .zero, configuration: config)
        wv.customUserAgent = browserUserAgent
        
        return wv
    }
    
    
    func getDownloadsDirectory() -> URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    }
    
    func cleanupTidyTabs() {
        let now = Date()
        let calendar = Calendar.current
        
        for (si, space) in spaces.enumerated() {
            let tabsToRemove = space.tabs.filter { tab in
                
                guard !tab.isPinned && !tab.isFavorite else { return false }
                
                switch closeTabsAfter {
                case "End of Day":
                    return !calendar.isDate(tab.lastVisited, inSameDayAs: now)
                case "1 Week":
                    let days = calendar.dateComponents([.day], from: tab.lastVisited, to: now).day ?? 0
                    return days >= 7
                case "1 Month":
                    let days = calendar.dateComponents([.day], from: tab.lastVisited, to: now).day ?? 0
                    return days >= 30
                default:
                    return false
                }
            }
            
            for tab in tabsToRemove {
                closeTab(tab.id)
            }
        }
    }
    
    
    func renameTab(id: UUID, newTitle: String) {
        if let si = activeSpaceIndex, let ti = spaces[si].tabs.firstIndex(where: { $0.id == id }) {
            spaces[si].tabs[ti].title = newTitle
            persist()
        }
    }
    
    func closeOtherTabs(keepId: UUID) {
        guard let si = activeSpaceIndex else { return }
        spaces[si].tabs.removeAll { $0.id != keepId && !$0.isPinned && !$0.isFavorite }
        persist()
    }
    
    func closeTabsBelow(id: UUID) {
        guard let si = activeSpaceIndex,
              let index = spaces[si].tabs.firstIndex(where: { $0.id == id }) else { return }
        
        let total = spaces[si].tabs.count
        if index < total - 1 {
            spaces[si].tabs.removeSubrange((index + 1)..<total)
        }
        persist()
    }
    
    
    
    func session(for tab: BrowserTab) -> TabSession {
        return getOrCreateSession(for: tab)
    }
    
    
    func updateFaviconURL(for url: URL) {
        guard let host = url.host else { return }
        let urlString = "https:
        
        
        if let si = activeSpaceIndex,
            let ti = spaces[si].tabs.firstIndex(where: { $0.id == activeTabId }) {
            
            
            if spaces[si].tabs[ti].favicon != urlString {
                var space = spaces[si]
                var tab = space.tabs[ti]
                tab.favicon = urlString
                space.tabs[ti] = tab
                spaces[si] = space
                
                
                objectWillChange.send()
            }
        }
    }
    
    
    var autocompleteSuggestions: [AutocompleteResult] {
        let input = omniboxText.lowercased().trimmingCharacters(in: .whitespaces)
        if input.isEmpty { return [] }
        
        var results: [AutocompleteResult] = []
        
        
        for space in spaces {
            for tab in space.tabs {
                if tab.title.lowercased().contains(input) || tab.url.absoluteString.contains(input) {
                    results.append(AutocompleteResult(
                        title: tab.title,
                        subtitle: tab.url.host ?? "",
                        url: tab.url,
                        type: .openTab,
                        icon: "arrow.right.square"
                    ))
                }
            }
        }
        
        
        let commonSites = [
            ("Google", "google.com"),
            ("YouTube", "youtube.com"),
            ("GitHub", "github.com"),
            ("Wikipedia", "wikipedia.org")
        ]
        
        for (name, domain) in commonSites where domain.contains(input) {
            if let url = URL(string: "https:
                results.append(AutocompleteResult(
                    title: name,
                    subtitle: domain,
                    url: url,
                    type: .history,
                    icon: "clock"
                ))
            }
        }
        
        return Array(results.prefix(5)) 
    }
    
    struct AutocompleteResult: Identifiable {
        let id = UUID()
        let title: String
        let subtitle: String
        let url: URL
        let type: ResultType
        let icon: String
        
        enum ResultType {
            case openTab, history, search
        }
    }
    
    var globalFavorites: [BrowserTab] {
        activeSpace?.tabs.filter { $0.isFavorite } ?? []
    }
    
    
    
    func updateBlockingRules() {
        AdBlockManager.shared.compileRules(for: adBlockLevel) { [weak self] ruleList in
            DispatchQueue.main.async {
                guard let self = self else { return }
                
                
                for session in self.tabSessions.values {
                    
                    session.webView.configuration.userContentController.removeAllContentRuleLists()
                    session.webView.configuration.userContentController.removeAllUserScripts()
                    
                    
                    if let list = ruleList {
                        session.webView.configuration.userContentController.add(list)
                    }
                    
                    
                    if let script = AdBlockManager.shared.getYouTubeScript(for: self.adBlockLevel) {
                        session.webView.configuration.userContentController.addUserScript(script)
                    }
                }
                
                
                self.activeWebView.reload()
                self.updateBlockingForActiveSite(url: self.activeWebView.url)
            }
        }
    }
    
    
    
    
    func applyBlocklists() {
        ContentBlockerManager.shared.getRuleList { [weak self] ruleList in
            guard let self = self, let list = ruleList else { return }
            
            DispatchQueue.main.async {
                
                for session in self.tabSessions.values {
                    session.webView.configuration.userContentController.removeAllContentRuleLists()
                    session.webView.configuration.userContentController.add(list)
                }
                
                
                let config = WKWebViewConfiguration()
                config.websiteDataStore = .default()
                config.userContentController.add(list)
                
                print("Blocklist applied successfully to all sessions")
            }
        }
    }

    private func applyBlocklists(to webView: WKWebView, enabled: Bool) {
        if !enabled {
            webView.configuration.userContentController.removeAllContentRuleLists()
            webView.configuration.userContentController.removeAllUserScripts()
            return
        }

        ContentBlockerManager.shared.getRuleList { list in
            guard let list else { return }
            DispatchQueue.main.async {
                webView.configuration.userContentController.removeAllContentRuleLists()
                webView.configuration.userContentController.add(list)
                if let script = AdBlockManager.shared.getYouTubeScript(for: self.adBlockLevel) {
                    webView.configuration.userContentController.addUserScript(script)
                }
            }
        }
    }
    
    func getOrCreateSession(for tab: BrowserTab) -> TabSession {
        if let existing = tabSessions[tab.id] {
            print("📋 Reusing existing session for tab: \(tab.title)")
            print("   Superview status: \(existing.webView.superview != nil ? "Has parent" : "NO SUPERVIEW")")
            
            existing.lastAccess = Date()
            
            
            if let si = activeSpaceIndex,
               let ti = spaces[si].tabs.firstIndex(where: { $0.id == tab.id }) {
                spaces[si].tabs[ti].state = tab.id == activeTabId ? .active : .warm
            }
            
            return existing
        }
        
        
        print("🆕 Creating NEW session for tab: \(tab.title)")
        
        
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.preferences.isElementFullscreenEnabled = true
        config.allowsAirPlayForMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        
        let session = TabSession(tabId: tab.id, configuration: config)
        session.webView.customUserAgent = browserUserAgent
        
        
        WebViewContainerManager.shared.addToHiddenContainer(session.webView)
        
        
        session.webView.navigationDelegate = makeNavigationDelegate(for: tab.id)
        
        
        let request = URLRequest(url: tab.url)
        session.webView.load(request)
        
        tabSessions[tab.id] = session
        
        
        if let si = activeSpaceIndex,
           let ti = spaces[si].tabs.firstIndex(where: { $0.id == tab.id }) {
            spaces[si].tabs[ti].state = .warm
        }
        print("🌐 WebView hierarchy after creation:")
        print(session.webView.hierarchyDebug)
        
        return session
    }
    
    
    private func applyRulesToWebView(_ ruleList: WKContentRuleList?) {
        
        webView.configuration.userContentController.removeAllContentRuleLists()
        webView.configuration.userContentController.removeAllUserScripts()
        
        
        if let list = ruleList {
            webView.configuration.userContentController.add(list)
        }
        
        
        if let script = AdBlockManager.shared.getYouTubeScript(for: adBlockLevel) {
            webView.configuration.userContentController.addUserScript(script)
        }
        
        
        webView.reload()
    }
    
    
    
    var activeSpaceIndex: Int? { spaces.firstIndex(where: { $0.id == activeSpaceId }) }
    
    var activeSpace: Space? {
        guard let i = activeSpaceIndex else { return nil }
        return spaces[i]
    }
    
    var activeTabs: [BrowserTab] {
        activeSpace?.tabs ?? []
    }

    var activeFolders: [TabFolder] {
        activeSpace?.folders ?? []
    }

    var ungroupedTabs: [BrowserTab] {
        let groupedIds = Set(activeFolders.flatMap { $0.tabIds })
        return activeTabs.filter { !groupedIds.contains($0.id) }
    }

    var ungroupedTabsSorted: [BrowserTab] {
        ungroupedTabs.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned && !b.isPinned }
            return false
        }
    }

    func tabs(in folder: TabFolder) -> [BrowserTab] {
        let idSet = Set(folder.tabIds)
        return activeTabs.filter { idSet.contains($0.id) }
    }

    func createFolder(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let si = activeSpaceIndex else { return }
        let folder = TabFolder(name: trimmed, tabIds: [])
        spaces[si].folders.insert(folder, at: 0)
        persist()
    }

    func renameFolder(_ folderId: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let si = activeSpaceIndex,
              let fi = spaces[si].folders.firstIndex(where: { $0.id == folderId })
        else { return }
        spaces[si].folders[fi].name = trimmed
        persist()
    }

    func emptyFolder(_ folderId: UUID) {
        guard let si = activeSpaceIndex,
              let fi = spaces[si].folders.firstIndex(where: { $0.id == folderId })
        else { return }
        spaces[si].folders[fi].tabIds.removeAll()
        persist()
    }

    func deleteFolder(_ folderId: UUID, closeTabs: Bool) {
        guard let si = activeSpaceIndex,
              let fi = spaces[si].folders.firstIndex(where: { $0.id == folderId })
        else { return }
        let tabIds = spaces[si].folders[fi].tabIds
        spaces[si].folders.remove(at: fi)
        if closeTabs {
            for tabId in tabIds {
                closeTab(tabId)
            }
        } else {
            persist()
        }
    }

    func setFolderColor(_ folderId: UUID, hex: String) {
        guard let si = activeSpaceIndex,
              let fi = spaces[si].folders.firstIndex(where: { $0.id == folderId })
        else { return }
        spaces[si].folders[fi].accentHex = hex
        persist()
    }

    func toggleFolderCollapsed(_ folderId: UUID) {
        guard let si = activeSpaceIndex,
              let fi = spaces[si].folders.firstIndex(where: { $0.id == folderId })
        else { return }
        spaces[si].folders[fi].isCollapsed.toggle()
        persist()
    }

    func moveTab(_ tabId: UUID, to folderId: UUID) {
        guard let si = activeSpaceIndex else { return }
        for index in spaces[si].folders.indices {
            spaces[si].folders[index].tabIds.removeAll { $0 == tabId }
        }
        if let fi = spaces[si].folders.firstIndex(where: { $0.id == folderId }) {
            spaces[si].folders[fi].tabIds.append(tabId)
        }
        persist()
    }

    func reorderTab(draggedId: UUID, targetId: UUID, targetFolderId: UUID?) {
        guard let si = activeSpaceIndex, draggedId != targetId else { return }

        if let folderId = targetFolderId,
           let fi = spaces[si].folders.firstIndex(where: { $0.id == folderId }) {
            for index in spaces[si].folders.indices where index != fi {
                spaces[si].folders[index].tabIds.removeAll { $0 == draggedId }
            }

            var tabIds = spaces[si].folders[fi].tabIds
            let fromIndex = tabIds.firstIndex(of: draggedId)
            let toIndex = tabIds.firstIndex(of: targetId) ?? tabIds.count

            if let fromIndex {
                tabIds.remove(at: fromIndex)
                let adjustedIndex = toIndex > fromIndex ? toIndex - 1 : toIndex
                tabIds.insert(draggedId, at: min(adjustedIndex, tabIds.count))
            } else {
                tabIds.insert(draggedId, at: min(toIndex, tabIds.count))
            }

            spaces[si].folders[fi].tabIds = tabIds
            persist()
            return
        }

        removeTabFromFolders(draggedId)

        guard let fromIndex = spaces[si].tabs.firstIndex(where: { $0.id == draggedId }),
              let toIndex = spaces[si].tabs.firstIndex(where: { $0.id == targetId })
        else { return }

        var tabs = spaces[si].tabs
        let moved = tabs.remove(at: fromIndex)
        let adjustedIndex = toIndex > fromIndex ? toIndex - 1 : toIndex
        tabs.insert(moved, at: min(adjustedIndex, tabs.count))
        spaces[si].tabs = tabs
        persist()
    }

    func removeTabFromFolders(_ tabId: UUID) {
        guard let si = activeSpaceIndex else { return }
        for index in spaces[si].folders.indices {
            spaces[si].folders[index].tabIds.removeAll { $0 == tabId }
        }
        persist()
    }

    func isTabInFolder(_ tabId: UUID) -> Bool {
        activeFolders.contains { $0.tabIds.contains(tabId) }
    }

    var currentHost: String {
        activeWebView.url?.host ?? "New Tab"
    }

    var isSecureConnection: Bool {
        activeWebView.url?.scheme == "https"
    }

    func isAdBlockDisabledForCurrentHost() -> Bool {
        guard let host = activeWebView.url?.host else { return false }
        return adBlockDisabledHosts.contains(host)
    }

    func setAdBlockDisabledForCurrentHost(_ disabled: Bool) {
        guard let host = activeWebView.url?.host else { return }
        if disabled {
            adBlockDisabledHosts.insert(host)
        } else {
            adBlockDisabledHosts.remove(host)
        }
        saveAdBlockDisabledHosts()
        updateBlockingForActiveSite(url: activeWebView.url)
        activeWebView.reload()
    }

    private func saveAdBlockDisabledHosts() {
        if let data = try? JSONEncoder().encode(adBlockDisabledHosts) {
            UserDefaults.standard.set(data, forKey: SettingsKeys.adBlockDisabledHosts)
        }
    }

    private func updateBlockingForActiveSite(url: URL?) {
        guard let host = url?.host else { return }
        let isDisabled = adBlockDisabledHosts.contains(host)
        applyBlocklists(to: activeWebView, enabled: !isDisabled && adBlockLevel != .off)
    }

    private func recordVisit(for url: URL) {
        guard var host = url.host else { return }
        if host.hasPrefix("www.") {
            host = String(host.dropFirst(4))
        }
        urlSuggestionCache[host, default: 0] += 1

        if urlSuggestionCache.count > maxSuggestionEntries {
            let sorted = urlSuggestionCache.sorted { $0.value < $1.value }
            let excess = urlSuggestionCache.count - maxSuggestionEntries
            for i in 0..<max(0, excess) {
                urlSuggestionCache.removeValue(forKey: sorted[i].key)
            }
        }

        if let data = try? JSONEncoder().encode(urlSuggestionCache) {
            UserDefaults.standard.set(data, forKey: SettingsKeys.urlSuggestionCache)
        }
    }

    private func frequentSites(matching input: String) -> [String] {
        let trimmed = input.lowercased()
        guard !trimmed.isEmpty else { return [] }
        return urlSuggestionCache
            .filter { $0.key.contains(trimmed) }
            .sorted { $0.value > $1.value }
            .map { $0.key }
            .prefix(4)
            .map { $0 }
    }
    
    private func persist() {
        BrowserStorage.save(spaces: spaces, activeSpaceId: activeSpaceId)
    }
    
    
    private func setupWebViewObservers(for webView: WKWebView) {
        
        observers.removeAll()
        
        
        observers.append(
            webView.observe(\.canGoBack) { [weak self] wv, _ in
                self?.canGoBack = wv.canGoBack
            }
        )
        
        observers.append(
            webView.observe(\.canGoForward) { [weak self] wv, _ in
                self?.canGoForward = wv.canGoForward
            }
        )
        
        observers.append(
            webView.observe(\.title) { [weak self] wv, _ in
                if let title = wv.title, !title.isEmpty {
                    self?.updateActiveTabTitle(title)
                }
            }
        )
        
        observers.append(
            webView.observe(\.url) { [weak self] wv, _ in
                if let url = wv.url {
                    self?.updateActiveTabURL(url)
                }
            }
        )
    }
    
    
    func loadActiveUrl() {
        guard let tab = activeTabs.first(where: { $0.id == activeTabId }) else {
            
            let config = WKWebViewConfiguration()
            let emptyWebView = WKWebView(frame: .zero, configuration: config)
            activeWebView = emptyWebView
            setupWebViewObservers(for: emptyWebView)
            return
        }
        
        
        if webView.url != tab.url {
            webView.load(URLRequest(url: tab.url))
        }
        
        updateFaviconURL(for: tab.url)
    }
    
    
    
    func switchSpace(to spaceId: UUID) {
        guard spaceId != activeSpaceId else { return }
        activeSpaceId = spaceId
        
        
        if let i = spaces.firstIndex(where: { $0.id == spaceId }) {
            if spaces[i].tabs.isEmpty {
                
                activeTabId = UUID() 
                spaces[i].activeTabId = nil
                
                
                
                let config = WKWebViewConfiguration()
                let emptyWebView = WKWebView(frame: .zero, configuration: config)
                activeWebView = emptyWebView
                setupWebViewObservers(for: emptyWebView)
            } else {
                
                activeTabId = spaces[i].activeTabId ?? spaces[i].tabs.first!.id
                spaces[i].activeTabId = activeTabId
                switchTab(to: activeTabId)
            }
        }
        
        persist()
        
    }

    func switchSpaceRelative(offset: Int) {
        guard !spaces.isEmpty, let currentIndex = activeSpaceIndex else { return }
        let clamped = offset == 0 ? 0 : (offset > 0 ? 1 : -1)
        let newIndex = (currentIndex + clamped + spaces.count) % spaces.count
        let target = spaces[newIndex]
        switchSpace(to: target.id)
    }
    
    
    func switchTab(to id: UUID) {
        guard let si = activeSpaceIndex,
              let tabIndex = spaces[si].tabs.firstIndex(where: { $0.id == id })
        else { return }
        
        print("🔀 Switching to tab: \(id)")
        
        
        let tab = spaces[si].tabs[tabIndex]
        let session = getOrCreateSession(for: tab)
        
        
        if session.webView.superview == nil {
            print("⚠️ CRITICAL: WebView still has no superview! Adding now.")
            WebViewContainerManager.shared.addToHiddenContainer(session.webView)
        }
        
        
        if let oldActiveIndex = spaces[si].tabs.firstIndex(where: { $0.id == activeTabId }) {
            spaces[si].tabs[oldActiveIndex].state = .warm
            
            
            if let oldSession = tabSessions[activeTabId] {
                oldSession.webView.evaluateJavaScript("""
                document.querySelectorAll('video, audio').forEach(media => {
                    media.pause();
                });
            """, completionHandler: nil)
            }
        }
        
        
        activeTabId = id
        spaces[si].activeTabId = id
        spaces[si].tabs[tabIndex].state = .active
        spaces[si].tabs[tabIndex].lastVisited = Date()
        
        
        self.activeWebView = session.webView
        self.setupWebViewObservers(for: session.webView)
        updateBlockingForActiveSite(url: session.webView.url)
        
        
        DispatchQueue.main.async {
            self.objectWillChange.send()
            print("✅ Tab switch complete")
        }
        
        persist()
    }
    
    private func completeTabSwitch(to id: UUID, session: TabSession, si: Int, tabIndex: Int) {
        
        if let oldActiveIndex = spaces[si].tabs.firstIndex(where: { $0.id == activeTabId }) {
            spaces[si].tabs[oldActiveIndex].state = .warm
            
            
            if let oldSession = tabSessions[activeTabId] {
                oldSession.webView.evaluateJavaScript("""
                document.querySelectorAll('video, audio').forEach(media => {
                    media.pause();
                });
            """, completionHandler: nil)
            }
        }
        
        
        activeTabId = id
        spaces[si].activeTabId = id
        spaces[si].tabs[tabIndex].state = .active
        spaces[si].tabs[tabIndex].lastVisited = Date()
        
        
        self.activeWebView = session.webView
        
        
        setupWebViewObservers(for: session.webView)
        
        
        DispatchQueue.main.async {
            self.objectWillChange.send()
            print("✅ Tab switch completed - UI updated")
            
            
#if DEBUG
            if let window = UIApplication.shared.windows.first {
                let flashView = UIView(frame: window.bounds)
                flashView.backgroundColor = .green.withAlphaComponent(0.3)
                window.addSubview(flashView)
                UIView.animate(withDuration: 0.1, animations: {
                    flashView.alpha = 0
                }) { _ in
                    flashView.removeFromSuperview()
                }
            }
#endif
        }
        
        persist()
    }
    
    private func makeNavigationDelegate(for tabId: UUID) -> WKNavigationDelegate {
        return TabNavigationDelegate(tabId: tabId, viewModel: self)
    }
    
    
    func preloadTabs(limit: Int = 3) {
        guard let si = activeSpaceIndex else { return }
        
        let candidates = spaces[si].tabs
            .filter { $0.id != activeTabId }
            .sorted { $0.lastVisited > $1.lastVisited }
            .prefix(limit)
        
        for tab in candidates {
            _ = session(for: tab)
        }
    }
    
    
    var faviconURL: String?
    
    
    func addNewTab() {
        
        
        isOmniboxVisible = true
        omniboxText = ""
        newTab = true
        
        
        
    }

    func openOmniboxForCurrentTab() {
        newTab = false
        omniboxText = activeWebView.url?.absoluteString ?? ""
        isOmniboxVisible = true
    }
    
    private func insertTab(_ tab: BrowserTab, into spaceId: UUID, makeActive: Bool) {
        guard let si = spaces.firstIndex(where: { $0.id == spaceId }) else { return }
        spaces[si].tabs.append(tab)
        if makeActive {
            activeSpaceId = spaceId
            activeTabId = tab.id
            spaces[si].activeTabId = tab.id
            
            
            if tab.url.absoluteString != "about:blank" {
                loadActiveUrl()
            }
        }
        persist()
    }
    
    func closeTab(_ id: UUID) {
        guard let si = activeSpaceIndex else { return }
        guard let index = spaces[si].tabs.firstIndex(where: { $0.id == id }) else { return }
        
        
        if let session = tabSessions[id] {
            session.webView.stopLoading()
            tabSessions.removeValue(forKey: id)
            print("removed")
        }
        
        spaces[si].tabs.remove(at: index)
        
        
        if spaces[si].tabs.isEmpty {








        } else {
            let newIndex = max(0, index - 1)
            let newActive = spaces[si].tabs[newIndex].id
            switchTab(to: newActive)
        }
        
        persist()
    }
    
    func updateActiveTabTitle(_ title: String?) {
        guard let si = activeSpaceIndex else { return }
        guard let ti = spaces[si].tabs.firstIndex(where: { $0.id == activeTabId }) else { return }
        guard let title else { return }
        
        spaces[si].tabs[ti].title = title
        persist()
    }
    
    
    func togglePin(tabId: UUID) {
        guard let si = activeSpaceIndex,
              let ti = spaces[si].tabs.firstIndex(where: { $0.id == tabId }) else { return }
        spaces[si].tabs[ti].isPinned.toggle()
        persist()
    }
    
    func toggleFavorite(tabId: UUID) {
        guard let si = activeSpaceIndex,
              let ti = spaces[si].tabs.firstIndex(where: { $0.id == tabId }) else { return }
        spaces[si].tabs[ti].isFavorite.toggle()
        persist()
    }
    
    func duplicateTab(tabId: UUID) {
        guard let si = activeSpaceIndex,
              let tab = spaces[si].tabs.first(where: { $0.id == tabId }) else { return }
        let copy = BrowserTab(title: tab.title, url: tab.url, favicon: tab.favicon, isPinned: false, isFavorite: false)
        spaces[si].tabs.insert(copy, at: 0)
        persist()
    }
    
    func moveTab(tabId: UUID, to spaceId: UUID) {
        guard let fromSI = activeSpaceIndex else { return }
        guard let fromTI = spaces[fromSI].tabs.firstIndex(where: { $0.id == tabId }) else { return }
        let tab = spaces[fromSI].tabs.remove(at: fromTI)
        
        guard let toSI = spaces.firstIndex(where: { $0.id == spaceId }) else { return }
        spaces[toSI].tabs.append(tab)
        
        
        if tabId == activeTabId {
            if spaces[fromSI].tabs.isEmpty {
                let newTab = BrowserTab(title: "New Tab", url: URL(string: "https:
                spaces[fromSI].tabs = [newTab]
                activeTabId = newTab.id
                spaces[fromSI].activeTabId = newTab.id
            } else {
                let newActive = spaces[fromSI].tabs.first!.id
                activeTabId = newActive
                spaces[fromSI].activeTabId = newActive
            }
            loadActiveUrl()
        }
        
        persist()
    }
    
    
    private func splitFirstToken(_ input: String) -> (token: String, remainder: String) {
        if let range = input.rangeOfCharacter(from: .whitespacesAndNewlines) {
            let token = String(input[..<range.lowerBound])
            let remainder = String(input[range.upperBound...])
            return (token, remainder)
        }
        return (input, "")
    }

    private func resolveSearchShortcut(from input: String) -> (key: String, base: String, query: String)? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard trimmed.lowercased().hasPrefix("@") else { return nil }

        let (token, remainder) = splitFirstToken(trimmed)
        let normalizedToken = token.trimmingCharacters(in: CharacterSet(charactersIn: ":,;."))
        let tokenLower = normalizedToken.lowercased()
        let keys = customSearchShortcuts.keys.sorted { $0.count > $1.count }

        for key in keys {
            let keyLower = key.lowercased()
            if tokenLower == keyLower, let base = customSearchShortcuts[key] {
                return (key, base, remainder.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            if tokenLower.hasPrefix(keyLower), tokenLower.count > keyLower.count, let base = customSearchShortcuts[key] {
                let startIndex = normalizedToken.index(normalizedToken.startIndex, offsetBy: key.count)
                let tail = String(normalizedToken[startIndex...])
                let combined = [tail, remainder].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: " ")
                return (key, base, combined)
            }
        }

        return nil
    }

    private func shortcutContext(for key: String) -> (name: String, icon: String) {
        switch key.lowercased() {
        case "@yt":
            return ("YouTube", "play.rectangle.fill")
        case "@wiki":
            return ("Wikipedia", "book.fill")
        default:
            return ("Shortcut", "magnifyingglass")
        }
    }

    func processOmniboxInput() {
        let trimmed = omniboxText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        
        var finalURL: URL?
        let searchQuery = trimmed
        
        
        if let shortcut = resolveSearchShortcut(from: searchQuery) {
            let encodedQuery = shortcut.query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            finalURL = URL(string: shortcut.base + encodedQuery)
        }
        
        else if searchQuery.contains(":
            finalURL = URL(string: searchQuery)
        }
        else if searchQuery.contains(".") && !searchQuery.contains(" ") {
            finalURL = URL(string: "https:
        }
        
        else {
            let q = searchQuery.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? searchQuery
            finalURL = URL(string: defaultSearchEngine.urlPrefix + q)
        }
        
        if let url = finalURL {
            
            if activeTabs.isEmpty || activeTabId == UUID() || newTab {
                
                let tab = BrowserTab(title: searchQuery, url: url, favicon: nil)
                insertTab(tab, into: activeSpaceId, makeActive: true)
                switchTab(to: tab.id)
                newTab = false
            } else {
                
                self.updateActiveTab(url: url, title: searchQuery)
            }
        }
        
        
        googleSuggestions = []
        
        isOmniboxVisible = false
        omniboxText = ""
    }
    
    
    func updateActiveTab(url: URL, title: String) {
        guard
            let si = activeSpaceIndex,
            let ti = spaces[si].tabs.firstIndex(where: { $0.id == activeTabId })
        else { return }
        
        
        spaces[si].tabs[ti].url = url
        spaces[si].tabs[ti].title = title
        spaces[si].tabs[ti].lastVisited = Date()
        
        
        let tab = spaces[si].tabs[ti]
        let session = getOrCreateSession(for: tab)
        
        
        if session.webView.url != url {
            session.webView.load(URLRequest(url: url))
        }
        
        
        if activeWebView != session.webView {
            activeWebView = session.webView
            setupWebViewObservers(for: session.webView)
        }
        
        persist()
    }
    
    func updateActiveTabURL(_ url: URL?) {
        guard let url = url, let si = activeSpaceIndex else { return }
        guard let ti = spaces[si].tabs.firstIndex(where: { $0.id == activeTabId }) else { return }
        
        
        if spaces[si].tabs[ti].url != url {
            var space = spaces[si]
            var tab = space.tabs[ti]
            tab.url = url
            tab.lastVisited = Date()

            recordVisit(for: url)
            updateBlockingForActiveSite(url: url)
            
            
            if let host = url.host {
                tab.favicon = "https:
            }
            
            space.tabs[ti] = tab
            spaces[si] = space
            persist()
            
            
            objectWillChange.send()
        }
    }
    
    var activeTabsSorted: [BrowserTab] {
        activeTabs.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned && !b.isPinned }
            return false 
        }
    }
    
    
    func addSpace(name: String, icon: String, hex: String) {
        let newSpace = Space(name: name, icon: icon, accentHex: hex)
        spaces.append(newSpace)
        persist()
    }
    
    func updateSpace(id: UUID, newName: String, newIcon: String, newHex: String) {
        if let index = spaces.firstIndex(where: { $0.id == id }) {
            spaces[index].name = newName
            spaces[index].icon = newIcon
            spaces[index].accentHex = newHex
            
            
            objectWillChange.send()
            persist()
        }
    }
    
    
    func deleteSpace(at offsets: IndexSet) {
        
        guard spaces.count > 1 else { return }
        
        let idsToDelete = offsets.map { spaces[$0].id }
        if idsToDelete.contains(activeSpaceId) {
            activeSpaceId = spaces.first(where: { !idsToDelete.contains($0.id) })?.id ?? spaces[0].id
        }
        
        spaces.remove(atOffsets: offsets)
        persist()
    }
    
    var omniboxContext: (name: String, icon: String) {
        let trimmed = omniboxText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let shortcut = resolveSearchShortcut(from: trimmed) {
            return shortcutContext(for: shortcut.key)
        }
        return (defaultSearchEngine.rawValue, "magnifyingglass")
    }
    
    
    func syncTabState(url: URL?, title: String?) {
        guard let si = activeSpaceIndex,
              let ti = spaces[si].tabs.firstIndex(where: { $0.id == activeTabId }) else { return }
        
        var updated = false
        var space = spaces[si]
        var tab = space.tabs[ti]
        
        if let url = url {
            
            if tab.url != url {
                tab.url = url
                updated = true
                
                
                if let host = url.host {
                    tab.favicon = "https:
                }
            }
        }
        
        if let title = title, !title.isEmpty, tab.title != title {
            tab.title = title
            updated = true
        }
        
        if updated {
            space.tabs[ti] = tab
            spaces[si] = space
            persist() 
            
            
            objectWillChange.send()
        }
    }
    
    
    var suggestions: [(title: String, subtitle: String, icon: String, action: String)] {
        let input = omniboxText.trimmingCharacters(in: .whitespaces)
        if input.isEmpty { return [] }
        
        var list: [(title: String, subtitle: String, icon: String, action: String)] = []
        
        
        let context = omniboxContext
        list.append((
            title: "Search \(context.name)",
            subtitle: input,
            icon: context.icon,
            action: "search"
        ))
        
        
        if !input.contains(" ") && input.contains(".") {
            list.append((
                title: "Open Website",
                subtitle: input.hasPrefix("http") ? input : "https:
                icon: "safari",
                action: "nav"
            ))
        }
        
        
        let quickLinks = ["apple.com", "github.com", "twitter.com"]
        for link in quickLinks where link.contains(input.lowercased()) {
            list.append((title: "Quick Link", subtitle: link, icon: "link", action: "nav"))
        }
        
        return list
    }
    
    
}

import WebKit
import Combine

class ContentBlockerManager: ObservableObject {
    static let shared = ContentBlockerManager()
    
    @Published var lastUpdated: Date?
    @Published var isUpdating: Bool = false
    @Published var ruleCount: Int = 0
    
    private let store = WKContentRuleListStore.default()
    private let listIdentifier = "EasyList_Combined"
    
    
    private let easyListURL = URL(string: "https:
    private let easyPrivacyURL = URL(string: "https:
    
    init() {
        checkStatus()
    }
    
    func checkStatus() {
        
        if let savedDate = UserDefaults.standard.object(forKey: "LastAdBlockUpdate") as? Date {
            self.lastUpdated = savedDate
        }
        
        store?.lookUpContentRuleList(forIdentifier: listIdentifier) { [weak self] list, _ in
            DispatchQueue.main.async {
                if list != nil {
                    
                    if self?.lastUpdated == nil {
                        self?.lastUpdated = Date()
                    }
                } else {
                    
                    self?.lastUpdated = nil
                }
            }
        }
    }
    
    
    func updateLists() {
        guard !isUpdating else { return }
        isUpdating = true
        
        let group = DispatchGroup()
        var combinedRules = ""
        
        
        group.enter()
        URLSession.shared.dataTask(with: easyListURL) { data, _, _ in
            if let data = data, let text = String(data: data, encoding: .utf8) {
                combinedRules += text + "\n"
            }
            group.leave()
        }.resume()
        
        
        group.enter()
        URLSession.shared.dataTask(with: easyPrivacyURL) { data, _, _ in
            if let data = data, let text = String(data: data, encoding: .utf8) {
                combinedRules += text + "\n"
            }
            group.leave()
        }.resume()
        
        group.notify(queue: .global(qos: .userInitiated)) { [weak self] in
            let jsonString = self?.parseEasyListToJSON(combinedRules) ?? "[]"
            
            self?.store?.compileContentRuleList(forIdentifier: self?.listIdentifier ?? "EasyList_Combined",
                                                encodedContentRuleList: jsonString) { list, error in
                DispatchQueue.main.async {
                    self?.isUpdating = false
                    if let error = error {
                        print("Compilation failed: \(error)")
                    } else {
                        
                        let now = Date()
                        self?.lastUpdated = now
                        UserDefaults.standard.set(now, forKey: "LastAdBlockUpdate")
                        
                        
                        NotificationCenter.default.post(name: NSNotification.Name("AdBlockRulesUpdated"), object: nil)
                    }
                }
            }
        }
    }
    
    
    
    
    private func parseEasyListToJSON(_ rawText: String) -> String {
        var rules: [[String: Any]] = []
        let lines = rawText.components(separatedBy: .newlines)
        
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            
            
            if trimmed.isEmpty || trimmed.hasPrefix("!") || trimmed.hasPrefix("[") || trimmed.hasPrefix("@@") {
                continue
            }
            
            
            if trimmed.contains("##") {
                let parts = trimmed.components(separatedBy: "##")
                if let selector = parts.last?.trimmingCharacters(in: .whitespaces), !selector.isEmpty {
                    rules.append([
                        "trigger": ["url-filter": ".*"],
                        "action": ["type": "css-display-none", "selector": selector]
                    ])
                }
                continue 
            }
            
            
            
            let baseFilter = trimmed.components(separatedBy: "$").first?.trimmingCharacters(in: .whitespaces) ?? ""
            
            
            guard !baseFilter.isEmpty else { continue }
            
            
            var pattern = baseFilter
            pattern = NSRegularExpression.escapedPattern(for: pattern)
            pattern = pattern.replacingOccurrences(of: "\\|\\|", with: "^https?:
            pattern = pattern.replacingOccurrences(of: "\\^", with: "[/:?&]")
            pattern = pattern.replacingOccurrences(of: "\\*", with: ".*")
            
            
            let finalPattern = pattern.trimmingCharacters(in: .whitespaces)
            guard !finalPattern.isEmpty && finalPattern != ".*" else { continue }
            
            if isRegexValid(finalPattern) {
                rules.append([
                    "trigger": ["url-filter": finalPattern],
                    "action": ["type": "block"]
                ])
            }
            
            
            if rules.count > 30000 { break }
        }
        
        let data = try? JSONSerialization.data(withJSONObject: rules, options: [])
        return String(data: data ?? Data(), encoding: .utf8) ?? "[]"
    }
    
    
    
    private func isRegexValid(_ pattern: String) -> Bool {
        do {
            _ = try NSRegularExpression(pattern: pattern)
            return true
        } catch {
            
            print("❌ Invalid Regex Found: \(pattern) | Error: \(error.localizedDescription)")
            return false
        }
    }
    
    
    
    func getRuleList(completion: @escaping (WKContentRuleList?) -> Void) {
        store?.lookUpContentRuleList(forIdentifier: listIdentifier) { list, error in
            completion(list)
        }
    }
}


struct WebViewWrapper: UIViewRepresentable {
    @ObservedObject var vm: BrowserViewModel
    let webView: WKWebView
    
    func makeCoordinator() -> Coordinator { Coordinator(vm: vm) }
    
    func makeUIView(context: Context) -> WKWebView {
        
        webView.uiDelegate = context.coordinator
        
        
        return webView
    }
    
    func updateUIView(_ uiView: WKWebView, context: Context) {
        
        
    }
    
    class Coordinator: NSObject, WKDownloadDelegate, WKUIDelegate {
        var vm: BrowserViewModel
        init(vm: BrowserViewModel) { self.vm = vm }
        
        
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences, decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
            if navigationAction.shouldPerformDownload {
                decisionHandler(.download, preferences)
            } else {
                decisionHandler(.allow, preferences)
            }
        }
        
        
        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if navigationResponse.canShowMIMEType {
                decisionHandler(.allow)
            } else {
                decisionHandler(.download)
            }
        }
        
        
        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
            download.delegate = self
        }
        
        
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            print("Navigation started to: \(webView.url?.absoluteString ?? "unknown")")
        }
        
        
        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            print("Navigation committed to: \(webView.url?.absoluteString ?? "unknown")")
            
            
            if let url = webView.url {
                vm.updateActiveTabURL(url)
                
                
                vm.updateFaviconURL(for: url)
            }
        }
        
        
        
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            print("Navigation finished: \(webView.url?.absoluteString ?? "unknown")")
            
            
            vm.syncTabState(url: webView.url, title: webView.title)
        }
        
        
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            print("Navigation failed: \(error)")
        }
        
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            print("Provisional navigation failed: \(error)")
        }
        
        func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
            let destination = vm.getDownloadsDirectory().appendingPathComponent(suggestedFilename)
            print("Downloading to: \(destination.path)")
            completionHandler(destination)
        }
        
        func downloadDidFinish(_ download: WKDownload) {
            print("Download Complete!")
        }
    }
}


extension WKWebView {
    var hierarchyDebug: String {
        var result = "WKWebView Hierarchy:\n"
        result += "  - Frame: \(frame)\n"
        result += "  - Superview: \(superview?.description ?? "NONE")\n"
        result += "  - Window: \(window?.description ?? "NONE")\n"
        
        
        var currentView: UIView? = self
        var level = 0
        while let view = currentView {
            result += "  \(String(repeating: "  ", count: level))↳ \(type(of: view))"
            if view.isHidden {
                result += " (hidden)"
            }
            result += "\n"
            currentView = view.superview
            level += 1
        }
        
        return result
    }
}






struct SidebarView: View {
    @ObservedObject var vm: BrowserViewModel
    @State private var showCreateFolderPrompt = false
    @State private var newFolderName = ""
    @State private var showRenameFolderPrompt = false
    @State private var renameFolderId: UUID?
    @State private var renameFolderName = ""
    @State private var editingSpace: Space?
    @State private var isUngroupDropTarget = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection
            
            ScrollView {
                VStack(spacing: 20) {
                    favoritesSection
                    tabListSection
                }
                .padding(.vertical, 10)
            }
            
            Spacer()
            
            bottomToolbar
        }
        .frame(width: 250)
        .background(sidebarBackground)
        .sheet(item: $editingSpace) { space in
            SpaceEditorView(vm: vm, space: space)
        }
        .alert("New Folder", isPresented: $showCreateFolderPrompt) {
            TextField("Folder Name", text: $newFolderName)
            Button("Create") {
                vm.createFolder(named: newFolderName)
                newFolderName = ""
            }
            Button("Cancel", role: .cancel) {
                newFolderName = ""
            }
        }
        .alert("Rename Folder", isPresented: $showRenameFolderPrompt) {
            TextField("Folder Name", text: $renameFolderName)
            Button("Save") {
                if let folderId = renameFolderId {
                    vm.renameFolder(folderId, to: renameFolderName)
                }
                renameFolderId = nil
                renameFolderName = ""
            }
            Button("Cancel", role: .cancel) {
                renameFolderId = nil
                renameFolderName = ""
            }
        }
    }
}


private extension SidebarView {
    
    
    var headerSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button(action: { /* Toggle Sidebar */ }) {
                Image(systemName: "sidebar.left")
                    .foregroundColor(.gray)
            }
            .padding(.top, 20)
            
            HStack(spacing: 10) {
                Image(systemName: vm.activeSpace?.icon ?? "square.stack.3d.up")
                Text(vm.activeSpace?.name ?? "Spaces")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Menu {
                    Button("Edit Space") {
                        if let space = vm.activeSpace {
                            editingSpace = space
                        }
                    }
                    Button("Create Folder") {
                        showCreateFolderPrompt = true
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundColor(.gray)
                }
                .buttonStyle(.plain)
            }
            .padding(10)
            .background(Color.white.opacity(0.06))
            .cornerRadius(10)
            
            Button(action: { vm.addNewTab() }) {
                SidebarItem(icon: "plus", title: "New Tab", isSelected: false)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }
    
    
    var favoritesSection: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: vm.globalFavorites.count == 1 ? 1 : 2)
        
        return LazyVGrid(columns: columns, spacing: 12) {
            ForEach(vm.globalFavorites) { tab in
                FavoriteTile(tab: tab, isActive: vm.activeTabId == tab.id) {
                    vm.switchTab(to: tab.id)
                }
                .contextMenu { TabContextMenu(vm: vm, tab: tab) }
            }
        }
        .padding(.horizontal, 12)
    }
    
    
    var tabListSection: some View {
        VStack(spacing: 8) {
            ForEach(vm.activeFolders) { folder in
                VStack(spacing: 4) {
                    HStack(spacing: 8) {
                        Image(systemName: "folder.fill")
                            .foregroundColor(Color(hex: folder.accentHex))
                        Text(folder.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                        Spacer()
                        Text("\(folder.tabIds.count)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.gray)
                        Image(systemName: folder.isCollapsed ? "chevron.right" : "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.gray)
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)
                    .background(Color.white.opacity(0.05))
                    .cornerRadius(10)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        vm.toggleFolderCollapsed(folder.id)
                    }
                    .highPriorityGesture(
                        TapGesture(count: 2).onEnded {
                            renameFolderId = folder.id
                            renameFolderName = folder.name
                            showRenameFolderPrompt = true
                        }
                    )
                    .contextMenu {
                        Button("Rename") {
                            renameFolderId = folder.id
                            renameFolderName = folder.name
                            showRenameFolderPrompt = true
                        }
                        Button(folder.isCollapsed ? "Expand" : "Collapse") {
                            vm.toggleFolderCollapsed(folder.id)
                        }
                        Divider()
                        Button("Empty Folder") {
                            vm.emptyFolder(folder.id)
                        }
                        Button("Move Tabs to Ungrouped") {
                            vm.emptyFolder(folder.id)
                        }
                        Divider()
                        Menu("Color") {
                            Button("Blue") { vm.setFolderColor(folder.id, hex: "#3B82F6") }
                            Button("Green") { vm.setFolderColor(folder.id, hex: "#10B981") }
                            Button("Orange") { vm.setFolderColor(folder.id, hex: "#F59E0B") }
                            Button("Purple") { vm.setFolderColor(folder.id, hex: "#8B5CF6") }
                            Button("Gray") { vm.setFolderColor(folder.id, hex: "#6B7280") }
                        }
                        Divider()
                        Button(role: .destructive, action: {
                            vm.deleteFolder(folder.id, closeTabs: false)
                        }) {
                            Text("Remove Folder")
                        }
                        Button(role: .destructive, action: {
                            vm.deleteFolder(folder.id, closeTabs: true)
                        }) {
                            Text("Delete Folder and Tabs")
                        }
                    }
                    .onDrop(of: [UTType.text], isTargeted: nil) { providers in
                        handleFolderDrop(providers: providers, folderId: folder.id)
                    }

                    if !folder.isCollapsed {
                        ForEach(vm.tabs(in: folder).filter { !$0.isFavorite }) { tab in
                            TabRowItem(tab: tab, isActive: vm.activeTabId == tab.id, action: {
                                vm.switchTab(to: tab.id)
                            }, onClose: {
                                vm.closeTab(tab.id)
                            })
                            .contextMenu { TabContextMenu(vm: vm, tab: tab) }
                            .onDrop(of: [UTType.text], isTargeted: nil) { providers in
                                handleTabDrop(providers: providers, targetTabId: tab.id, targetFolderId: folder.id)
                            }
                        }
                    }
                }
                .padding(.horizontal, 4)
            }

            if !vm.activeFolders.isEmpty && !vm.ungroupedTabsSorted.isEmpty {
                Divider().padding(.vertical, 6)
            }

            VStack(spacing: 6) {
                ForEach(vm.ungroupedTabsSorted.filter { !$0.isFavorite }) { tab in
                    TabRowItem(tab: tab, isActive: vm.activeTabId == tab.id, action: {
                        vm.switchTab(to: tab.id)
                    }, onClose: {
                        vm.closeTab(tab.id)
                    })
                    .contextMenu { TabContextMenu(vm: vm, tab: tab) }
                    .onDrop(of: [UTType.text], isTargeted: nil) { providers in
                        handleTabDrop(providers: providers, targetTabId: tab.id, targetFolderId: nil)
                    }
                }
            }
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isUngroupDropTarget ? Color.blue.opacity(0.18) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isUngroupDropTarget ? Color.blue.opacity(0.35) : Color.clear, lineWidth: 1)
            )
            .onDrop(of: [UTType.text], isTargeted: $isUngroupDropTarget) { providers in
                handleUngroupDrop(providers: providers)
            }
        }
        .padding(.horizontal, 8)
    }

    func handleFolderDrop(providers: [NSItemProvider], folderId: UUID) -> Bool {
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.text.identifier, options: nil) { item, _ in
                let value: String?
                if let data = item as? Data {
                    value = String(data: data, encoding: .utf8)
                } else if let string = item as? String {
                    value = string
                } else if let string = item as? NSString {
                    value = string as String
                } else {
                    value = nil
                }

                guard let idString = value,
                      let tabId = UUID(uuidString: idString.trimmingCharacters(in: .whitespacesAndNewlines))
                else { return }

                DispatchQueue.main.async {
                    vm.moveTab(tabId, to: folderId)
                }
            }
            return true
        }
        return false
    }

    func handleTabDrop(providers: [NSItemProvider], targetTabId: UUID, targetFolderId: UUID?) -> Bool {
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.text.identifier, options: nil) { item, _ in
                let value: String?
                if let data = item as? Data {
                    value = String(data: data, encoding: .utf8)
                } else if let string = item as? String {
                    value = string
                } else if let string = item as? NSString {
                    value = string as String
                } else {
                    value = nil
                }

                guard let idString = value,
                      let draggedId = UUID(uuidString: idString.trimmingCharacters(in: .whitespacesAndNewlines))
                else { return }

                DispatchQueue.main.async {
                    vm.reorderTab(draggedId: draggedId, targetId: targetTabId, targetFolderId: targetFolderId)
                }
            }
            return true
        }
        return false
    }

    func handleUngroupDrop(providers: [NSItemProvider]) -> Bool {
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.text.identifier, options: nil) { item, _ in
                let value: String?
                if let data = item as? Data {
                    value = String(data: data, encoding: .utf8)
                } else if let string = item as? String {
                    value = string
                } else if let string = item as? NSString {
                    value = string as String
                } else {
                    value = nil
                }

                guard let idString = value,
                      let draggedId = UUID(uuidString: idString.trimmingCharacters(in: .whitespacesAndNewlines))
                else { return }

                DispatchQueue.main.async {
                    vm.removeTabFromFolders(draggedId)
                }
            }
            return true
        }
        return false
    }
    
    
    var bottomToolbar: some View {
        HStack(spacing: 0) {
            Menu {
                Button("Settings", systemImage: "gear") { vm.showSettings = true }
                Button("Downloads", systemImage: "arrow.down.circle") { openDownloads() }
            } label: {
                Image(systemName: "archivebox").padding(10)
            }
            
            Spacer()
            
            HStack(spacing: 4) {
                ForEach(vm.spaces) { space in
                    Button { vm.switchSpace(to: space.id) } label: {
                        Image(systemName: space.icon)
                            .opacity(vm.activeSpaceId == space.id ? 1.0 : 0.5)
                            .padding(8)
                    }
                }
            }
        }
        .font(.system(size: 14))
        .foregroundColor(.gray)
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }
    
    var sidebarBackground: some View {
        ZStack {
            Color(red: 22/255, green: 28/255, blue: 38/255)
            vm.activeSpace?.themeColor.opacity(0.2)
        }
    }
    
    func openDownloads() {
        let url = vm.getDownloadsDirectory()
#if os(macOS)
        NSWorkspace.shared.open(url)
#else
        
#endif
    }
}



struct FavoriteTile: View {
    let tab: BrowserTab
    let isActive: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            ZStack {
                AsyncImage(url: URL(string: tab.favicon ?? "")) { img in
                    img.resizable().aspectRatio(contentMode: .fit)
                } placeholder: {
                    Image(systemName: "globe")
                }
                .frame(width: 24, height: 24)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(Color.white.opacity(isActive ? 0.15 : 0.05))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isActive ? Color.blue.opacity(0.5) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onDrag {
            NSItemProvider(object: tab.id.uuidString as NSString)
        }
    }
}

struct TabRowItem: View {
    let tab: BrowserTab
    let isActive: Bool
    let action: () -> Void
    let onClose: (() -> Void)?
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 10) {
            AsyncImage(url: URL(string: tab.favicon ?? "")) { img in
                img.resizable()
            } placeholder: {
                Image(systemName: "globe")
            }
            .frame(width: 16, height: 16)
            
            Text(tab.title)
                .lineLimit(1)
                .font(.system(size: 13))
                .opacity(tab.state == .cold ? 0.6 : 1.0) 
                .italic(tab.state == .cold)
            
            Spacer()

            if let onClose, isHovering {
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                }
                .buttonStyle(.plain)
            } else if tab.isPinned {
                Image(systemName: "pin.fill").font(.system(size: 10))
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 12)
        .background(isActive ? Color.white.opacity(0.1) : Color.clear)
        .cornerRadius(8)
        .foregroundColor(isActive ? .white : .gray)
        .frame(minHeight: 40)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .onHover { hovering in
            isHovering = hovering
        }
        .onDrag {
            NSItemProvider(object: tab.id.uuidString as NSString)
        }
    }
}


struct TabContextMenu: View {
    @ObservedObject var vm: BrowserViewModel
    let tab: BrowserTab
    
    var body: some View {
        Group {
            
            Button { vm.switchTab(to: tab.id); vm.webView.reload() } label: {
                Label("Reload Tab", systemImage: "arrow.clockwise")
            }
            
            Divider()
            
            
            Button { vm.toggleFavorite(tabId: tab.id) } label: {
                Label(tab.isFavorite ? "Unfavorite" : "Favorite",
                      systemImage: tab.isFavorite ? "star.slash" : "star")
            }
            
            Button { vm.togglePin(tabId: tab.id) } label: {
                Label(tab.isPinned ? "Unpin" : "Pin",
                      systemImage: tab.isPinned ? "pin" : "pin.fill")
            }

            if !vm.activeFolders.isEmpty {
                Menu {
                    ForEach(vm.activeFolders) { folder in
                        Button(folder.name) { vm.moveTab(tab.id, to: folder.id) }
                    }
                } label: {
                    Label("Move to Folder", systemImage: "folder")
                }
            }

            if vm.isTabInFolder(tab.id) {
                Button { vm.removeTabFromFolders(tab.id) } label: {
                    Label("Remove from Folder", systemImage: "folder.badge.minus")
                }
            }
            
            Menu {
                ForEach(vm.spaces.filter { $0.id != vm.activeSpaceId }) { space in
                    Button(space.name) { vm.moveTab(tabId: tab.id, to: space.id) }
                }
            } label: {
                Label("Move to Space", systemImage: "square.grid.2x2")
            }
            
            Divider()
            
            
            Button {
                UIPasteboard.general.string = tab.url.absoluteString
            } label: {
                Label("Copy URL", systemImage: "doc.on.doc")
            }
            
            Button {
                shareURL(tab.url, title: tab.title)
            } label: {
                Label("Share...", systemImage: "square.and.arrow.up")
            }
            
            Button { vm.duplicateTab(tabId: tab.id) } label: {
                Label("Duplicate Tab", systemImage: "plus.square.on.square")
            }
            
            Button {
                vm.webView.evaluateJavaScript("document.querySelector('video').webkitSetPresentationMode('picture-in-picture')")
            } label: {
                Label("Start Picture in Picture", systemImage: "pip.fill")
            }
            
            
            Divider()
            
            
            Button(role: .destructive) {
                vm.closeTab(tab.id)
            } label: {
                Label("Close Tab", systemImage: "xmark")
            }
        }
    }
    
    
    private func shareURL(_ url: URL, title: String) {
#if os(iOS)
        let activityVC = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootVC = windowScene.windows.first?.rootViewController {
            
            
            if let popover = activityVC.popoverPresentationController {
                popover.sourceView = rootVC.view
                popover.sourceRect = CGRect(x: UIScreen.main.bounds.width / 2, y: UIScreen.main.bounds.height / 2, width: 0, height: 0)
                popover.permittedArrowDirections = []
            }
            
            rootVC.present(activityVC, animated: true)
        }
#elseif os(macOS)
        let picker = NSSharingServicePicker(items: [url])
        
        picker.show(relativeTo: .zero, of: NSApp.keyWindow?.contentView ?? NSView(), preferredEdge: .minY)
#endif
    }
}


struct SidebarItem: View {
    let icon: String
    let title: String
    let isSelected: Bool
    
    var body: some View {
        HStack {
            Image(systemName: icon)
            Text(title)
                .font(.system(size: 14, weight: .medium))
            Spacer()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .foregroundColor(isSelected ? .white : .gray)
    }
}

struct SettingsView: View {
    @ObservedObject var vm: BrowserViewModel
    @State private var selectedTab: String = "Search"
    
    var body: some View {
        HStack(spacing: 0) {
            
            VStack(alignment: .leading, spacing: 12) {
                Text("Settings").font(.title2).bold()
                VStack(spacing: 4) {
                    SidebarItem2(icon: "magnifyingglass", title: "Search", id: "Search", selection: $selectedTab)
                    SidebarItem2(icon: "rectangle.stack", title: "Spaces", id: "Spaces", selection: $selectedTab)
                    SidebarItem2(icon: "rectangle.on.rectangle", title: "Tabs", id: "Tabs", selection: $selectedTab)
                    SidebarItem2(icon: "lightbulb.2.fill", title: "Appearance", id: "Appearance", selection: $selectedTab)
                    SidebarItem2(icon: "hand.raised.fill", title: "Privacy & AdBlock", id: "Privacy", selection: $selectedTab)
                }
                .padding(.top, 20)
                Spacer()
                Button("Done") { vm.showSettings = false }
                    .buttonStyle(.borderedProminent)
            }
            .padding(24)
            .frame(width: 250)
            .background(Color.white.opacity(0.05))
            
            Divider()
            
            
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    switch selectedTab {
                    case "Search": SearchSettingsSection(vm: vm)
                    case "Spaces": ProfilesSettingsSection(vm: vm)
                    case "Privacy": PrivacySettingsSection(vm: vm)
                    case "Tabs": TabsSettingsSection(vm: vm)
                    case "Appearance": AppearanceSettingsSection(vm: vm)
                    default: Text("Coming Soon")
                    }
                }
                .padding(40)
            }
        }
        .frame(width: 800, height: 550)
        .haloGlass(
            cornerRadius: 24,
            tint: (vm.activeSpace?.themeColor ?? .blue).opacity(0.2)
        )
        .shadow(radius: 30)
    }
}

struct TabsSettingsSection: View {
    @ObservedObject var vm: BrowserViewModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 25) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Tabs").font(.title2).bold()
                Text("Manage how your browser handles memory and tab lifecycle.").font(.subheadline).foregroundColor(.gray)
            }
            
            
            VStack(alignment: .leading, spacing: 12) {
                Text("Close Tabs After").font(.subheadline).bold()
                Picker("", selection: $vm.closeTabsAfter) {
                    Text("Never").tag("Never")
                    Text("End of Day").tag("End of Day")
                    Text("1 Week").tag("1 Week")
                    Text("1 Month").tag("1 Month")
                }
                .pickerStyle(.segmented)
            }
            
            Divider()
            
            
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Tab Cache Memory").font(.subheadline).bold()
                    Spacer()
                    Text("\(String(format: "%.1f", vm.tabCacheLimitGB)) GB").monospaced()
                }
                Slider(value: $vm.tabCacheLimitGB, in: 0.5...4.0, step: 0.1)
                Text("Limits how much RAM background tabs can consume before being moved to a 'Cold' state.")
                    .font(.caption).foregroundColor(.gray)
            }
            
            Toggle("High RAM Startup Mode", isOn: $vm.highRamStartupMode)
                .toggleStyle(SwitchToggleStyle(tint: vm.accentColors[vm.selectedAccentColor] ?? .blue))
        }
    }
}

struct AppearanceSettingsSection: View {
    @ObservedObject var vm: BrowserViewModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 25) {
            
            VStack(alignment: .leading, spacing: 4) {
                Text("Appearance").font(.title2).bold()
                Text("Match Halo to your light or dark setup.").font(.subheadline).foregroundColor(.gray)
            }
            
            
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Theme").font(.subheadline).bold()
                    Spacer()
                    Picker("", selection: $vm.selectedTheme) {
                        Text("System").tag("System")
                        Text("Light").tag("Light")
                        Text("Dark").tag("Dark")
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 250)
                }
                Text("Use System to follow your device. Beam applies changes instantly.")
                    .font(.caption).foregroundColor(.gray)
            }
            
            Divider()
            
            
            VStack(alignment: .leading, spacing: 12) {
                Text("Accent Color").font(.subheadline).bold()
                Text("Choose a color for buttons, links, and interactive elements.")
                    .font(.caption).foregroundColor(.gray)
                
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(vm.accentColors.keys.sorted(), id: \.self) { colorName in
                            ZStack {
                                Circle()
                                    .fill(vm.accentColors[colorName] ?? .blue)
                                    .frame(width: 34, height: 34)
                                    .onTapGesture { vm.selectedAccentColor = colorName }
                                
                                if vm.selectedAccentColor == colorName {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(.white)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            
            Divider()
            
            
            VStack(spacing: 18) {
                AppearanceToggle(
                    title: "Show Theme Color in Collapsed Sidebar",
                    subtitle: "Display space theme color when sidebar is collapsed",
                    isOn: $vm.showThemeInCollapsedSidebar,
                    tint: .blue
                )
                
                AppearanceToggle(
                    title: "Show Collapsed Sidebar Indicator",
                    subtitle: "Display the vertical line indicator when the sidebar is collapsed",
                    isOn: $vm.showCollapsedSidebarIndicator,
                    tint: .blue
                )
                
                AppearanceToggle(
                    title: "Sidebar on Right Side",
                    subtitle: "Move the sidebar to the right side of the screen",
                    isOn: $vm.sidebarOnRightSide,
                    tint: .blue
                )
            }
        }
    }
}

struct AppearanceToggle: View {
    let title: String
    let subtitle: String
    @Binding var isOn: Bool
    let tint: Color
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline).bold()
                Text(subtitle).font(.caption2).foregroundColor(.gray)
            }
            Spacer()
            Toggle("", isOn: $isOn)
                .toggleStyle(SwitchToggleStyle(tint: tint))
                .labelsHidden()
        }
    }
}

struct PrivacySettingsSection: View {
    @ObservedObject var vm: BrowserViewModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Privacy & Security").font(.title3).bold()
            
            GroupBox("Ad Blocking") {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Blocking Level", selection: $vm.adBlockLevel) {
                        ForEach(AdBlockLevel.allCases, id: \.self) { level in
                            Text(level.rawValue).tag(level)
                        }
                    }
                    .pickerStyle(.segmented)
                    
                    HStack(spacing: 12) {
                        Image(systemName: getIcon(for: vm.adBlockLevel))
                            .font(.title2)
                            .foregroundColor(getColor(for: vm.adBlockLevel))
                        
                        Text(getDescription(for: vm.adBlockLevel))
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                    .padding(.top, 8)
                    AdBlockSettingsView()
                }
                .padding(8)
            }
            
            GroupBox("Permissions") {
                VStack(alignment: .leading) {
                    HStack {
                        Image(systemName: "camera.fill")
                        Text("Camera Access")
                        Spacer()
                        Text("Allowed").foregroundColor(.green)
                    }
                    Divider()
                    HStack {
                        Image(systemName: "mic.fill")
                        Text("Microphone Access")
                        Spacer()
                        Text("Allowed").foregroundColor(.green)
                    }
                }
                .font(.system(size: 13))
            }
        }
    }
    
    func getIcon(for level: AdBlockLevel) -> String {
        switch level {
        case .off: return "shield.slash"
        case .basic: return "shield"
        case .balanced: return "shield.checkered"
        case .extreme: return "bolt.shield.fill"
        }
    }
    
    func getColor(for level: AdBlockLevel) -> Color {
        switch level {
        case .off: return .red
        case .basic: return .blue
        case .balanced: return .green
        case .extreme: return .purple
        }
    }
    
    func getDescription(for level: AdBlockLevel) -> String {
        switch level {
        case .off: return "No protection. Ads and trackers are allowed."
        case .basic: return "Blocks known data trackers and analytics."
        case .balanced: return "Blocks trackers and most annoying banner ads. (Recommended)"
        case .extreme: return "Blocks everything including cosmetic elements. May break some sites."
        }
    }
}

struct AdBlockSettingsView: View {
    @StateObject var manager = ContentBlockerManager.shared
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Filter Lists").font(.title3).bold()
            Text("EasyList and EasyPrivacy (Blocks ads & trackers)")
                .font(.caption)
                .foregroundColor(.gray)
            
            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "checklist")
                            .foregroundColor(.blue)
                        
                        VStack(alignment: .leading) {
                            if let date = manager.lastUpdated {
                                Text("Last updated: \(date.formatted(.relative(presentation: .named)))")
                                    .font(.system(size: 14, weight: .medium))
                            } else {
                                Text("Not downloaded yet")
                                    .font(.system(size: 14, weight: .medium))
                            }
                        }
                        Spacer()
                    }
                    
                    Divider()
                    
                    Button(action: {
                        manager.updateLists()
                    }) {
                        HStack {
                            if manager.isUpdating {
                                ProgressView()
                                    .scaleEffect(0.8)
                                Text("Updating...")
                            } else {
                                Image(systemName: "arrow.clockwise")
                                Text("Update Now")
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                    .disabled(manager.isUpdating)
                    
                    HStack {
                        Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                        Text("EasyList")
                        Spacer()
                        Text(manager.lastUpdated != nil ? "Active" : "Missing").foregroundColor(.gray)
                    }
                    .font(.caption)
                    
                    HStack {
                        Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                        Text("EasyPrivacy")
                        Spacer()
                        Text(manager.lastUpdated != nil ? "Active" : "Missing").foregroundColor(.gray)
                    }
                    .font(.caption)
                }
                .padding(12)
            }
        }
    }
}



struct SearchSettingsSection: View {
    @ObservedObject var vm: BrowserViewModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Search").font(.title3).bold()
            
            GroupBox("Default Engine") {
                Picker("Default Engine", selection: $vm.defaultSearchEngine) {
                    ForEach(SearchEngine.allCases, id: \.self) { engine in
                        Text(engine.rawValue).tag(engine)
                    }
                }
                .pickerStyle(.menu)
            }
            
            GroupBox("Search Shortcuts") {
                VStack(alignment: .leading) {
                    ForEach(vm.customSearchShortcuts.sorted(by: <), id: \.key) { key, value in
                        HStack {
                            Text(key).bold().frame(width: 60, alignment: .leading)
                            Text(value).font(.caption).foregroundColor(.gray)
                        }
                    }
                    Text("Tip: Type @yt in the search bar followed by your query.")
                        .font(.caption2).italic().padding(.top, 8)
                }
            }
        }
    }
}

struct ProfilesSettingsSection: View {
    @ObservedObject var vm: BrowserViewModel
    @State private var newSpaceName = ""
    @State private var editingSpace: Space? 
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Spaces").font(.title3).bold()
            
            List {
                ForEach(vm.spaces) { space in
                    HStack {
                        Image(systemName: space.icon)
                            .foregroundColor(Color(hex: space.accentHex))
                            .frame(width: 20)
                        
                        Text(space.name)
                        
                        Spacer()
                        
                        Button {
                            editingSpace = space
                        } label: {
                            Image(systemName: "pencil.circle.fill")
                                .foregroundColor(.gray)
                        }
                        .buttonStyle(.plain)
                        
                        Circle()
                            .fill(Color(hex: space.accentHex))
                            .frame(width: 12, height: 12)
                    }
                }
                .onDelete(perform: vm.deleteSpace)
            }
            .frame(height: 250)
            .cornerRadius(10)
            
            HStack {
                TextField("New Space Name", text: $newSpaceName)
                    .textFieldStyle(.roundedBorder)
                
                Button("Add Space") {
                    if !newSpaceName.isEmpty {
                        vm.addSpace(name: newSpaceName, icon: "folder", hex: "#3B82F6")
                        newSpaceName = ""
                    }
                }
                .buttonStyle(.bordered)
            }
        }
        
        .sheet(item: $editingSpace) { space in
            SpaceEditorView(vm: vm, space: space)
        }
    }
}


struct SpaceEditorView: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var vm: BrowserViewModel
    let space: Space
    
    @State private var name: String
    @State private var icon: String
    @State private var accentColor: Color
    
    
    let icons: [String] = [
        
        "house.fill", "person.fill", "heart.fill", "star.fill", "bookmark.fill",
        
        
        "briefcase.fill", "building.2.fill", "suitcase.fill",
        "chart.bar.fill", "chart.line.uptrend.xyaxis", "calendar",
        
        
        "book.fill", "books.vertical.fill", "graduationcap.fill",
        "magnifyingglass", "doc.text.fill", "folder.fill",
        
        
        "cpu", "terminal.fill", "chevron.left.slash.chevron.right",
        "gearshape.fill", "hammer.fill", "wrench.and.screwdriver.fill",
        
        
        "globe", "safari.fill", "network", "link", "icloud.fill",
        
        
        "brain", "pencil", "square.and.pencil", "lightbulb.fill", "quote.bubble.fill",
        
        
        "cart.fill", "bag.fill", "creditcard.fill", "dollarsign.circle.fill", "banknote.fill",
        
        
        "gamecontroller.fill", "play.rectangle.fill", "music.note.list", "film.fill", "tv.fill",
        
        
        "airplane", "map.fill", "location.fill", "globe.europe.africa.fill", "car.fill",
        
        
        "lock.fill", "shield.fill", "key.fill", "eye.slash.fill"
    ]
    
    init(vm: BrowserViewModel, space: Space) {
        self.vm = vm
        self.space = space
        _name = State(initialValue: space.name)
        _icon = State(initialValue: space.icon)
        _accentColor = State(initialValue: Color(hex: space.accentHex))
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Space Details") {
                    TextField("Space Name", text: $name)
                    ColorPicker("Theme Color", selection: $accentColor)
                }
                
                Section("Icon") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 45))], spacing: 10) {
                        ForEach(icons, id: \.self) { symbol in
                            Image(systemName: symbol)
                                .font(.title3)
                                .frame(width: 40, height: 40)
                                .background(icon == symbol ? accentColor.opacity(0.2) : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .onTapGesture { icon = symbol }
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
            .navigationTitle("Edit Space")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        vm.updateSpace(id: space.id, newName: name, newIcon: icon, newHex: accentColor.toHex() ?? "#00000")
                        dismiss()
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}




struct SidebarItem2: View {
    let icon: String
    let title: String
    let id: String
    @Binding var selection: String
    
    var body: some View {
        Button(action: { selection = id }) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .frame(width: 20)
                Text(title)
                    .font(.body)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selection == id ? Color.blue.opacity(0.2) : Color.clear)
            .contentShape(RoundedRectangle(cornerRadius: 8))
            .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }
}



class WebViewContainerManager {
    static let shared = WebViewContainerManager()
    
    private let hiddenContainer: UIView
    private var webViewsInContainer: Set<WKWebView> = []
    
    private init() {
        
        hiddenContainer = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        hiddenContainer.isHidden = true
        hiddenContainer.clipsToBounds = true
        
        
        DispatchQueue.main.async {
            if let window = UIApplication.shared.windows.first {
                window.addSubview(self.hiddenContainer)
                print("🌐 Hidden container added to window")
            }
        }
    }
    
    func addToHiddenContainer(_ webView: WKWebView) {
        guard webView.superview == nil else {
            print("🌐 WebView already has superview")
            return
        }
        
        hiddenContainer.addSubview(webView)
        webViewsInContainer.insert(webView)
        webView.frame = hiddenContainer.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        
        print("🌐 WebView added to hidden container. Total: \(webViewsInContainer.count)")
    }
    
    func removeFromContainer(_ webView: WKWebView) {
        webView.removeFromSuperview()
        webViewsInContainer.remove(webView)
    }
    
    func cleanup() {
        for webView in webViewsInContainer {
            webView.removeFromSuperview()
        }
        webViewsInContainer.removeAll()
        hiddenContainer.removeFromSuperview()
    }
}


struct WebContainerView: View {
    @ObservedObject var vm: BrowserViewModel
    
    var body: some View {
        VStack(spacing: 0) {
            
            HStack(spacing: 16) {
                
                HStack(spacing: 20) {
                    Button(action: { vm.activeWebView.goBack() }) {
                        Image(systemName: "arrow.left")
                    }
                    .disabled(!vm.canGoBack)
                    .foregroundColor(vm.canGoBack ? .primary : .gray)
                    
                    Button(action: { vm.activeWebView.goForward() }) {
                        Image(systemName: "arrow.right")
                    }
                    .disabled(!vm.canGoForward)
                    .foregroundColor(vm.canGoForward ? .primary : .gray)
                    
                    Button(action: { vm.activeWebView.reload() }) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .foregroundColor(.primary)
                }
                
                Spacer()
                
                
                HStack(spacing: 8) {
                    Button(action: {
                        vm.isShowingSecurityStatus = true
                    }) {
                        Image(systemName: vm.isSecureConnection ? "lock.fill" : "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundColor(vm.isSecureConnection ? .green : .yellow)
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)

                    Button(action: {
                        vm.openOmniboxForCurrentTab()
                    }) {
                        Text(vm.currentHost)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(minWidth: 200)
                .background(Color.white.opacity(0.12))
                .cornerRadius(8)
                
                Spacer()
                
                HStack(spacing: 20) {
                    Image(systemName: "square.and.arrow.up")
                    Image(systemName: "gearshape")
                }
                .foregroundColor(.primary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .haloGlass(
                cornerRadius: 14,
                tint: (vm.activeSpace?.themeColor ?? .blue).opacity(0.18)
            )
            
            
            WebViewWrapper(vm: vm, webView: vm.activeWebView)
                .id(vm.activeTabId) 
        }
        .background(Color.white)
        .cornerRadius(12)
        .padding(.vertical, 10)
        .padding(.trailing, 10)
    }
}



struct ContentView: View {
    @StateObject private var vm = BrowserViewModel()
    @State private var activeFloatingWindow: FloatingWindowType?
    
    enum FloatingWindowType {
        case tldr, help, settings
    }
    
    var body: some View {
        ZStack {
            
            HStack(spacing: 0) {
                SidebarView(vm: vm)
                
                
                ZStack {
                    Color(red: 22/255, green: 28/255, blue: 38/255)
                    vm.activeSpace?.themeColor.opacity(0.2)
                    if vm.activeTabs.isEmpty {
                        VStack {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 50))
                                .foregroundColor(.gray)
                            Text("No tabs in this space")
                                .font(.headline)
                                .foregroundColor(.gray)
                            Button("Open New Tab") {
                                vm.isOmniboxVisible = true
                            }
                            .buttonStyle(.borderedProminent)
                            .padding(.top, 10)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        WebContainerView(vm: vm)
                    }
                }
            }
            
            
            if vm.isOmniboxVisible {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .zIndex(1)
                    .onTapGesture {
                        
                        vm.isOmniboxVisible = false
                    }
            }

            
            if vm.isShowingTLDR || vm.isShowingHelp || vm.showSettings || vm.isShowingPageChat || vm.isShowingSecurityStatus {
                Color.black.opacity(0.15)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .zIndex(1)
                    .allowsHitTesting(false)
            }
            
            
            if vm.isOmniboxVisible {
                OmniboxView(vm: vm)
                    .transition(.opacity.animation(.easeInOut(duration: 0.2)))
                    .zIndex(2)
            }
            
            
            if vm.isShowingTLDR {
                TLDRView(vm: vm, isShowing: $vm.isShowingTLDR)
                    .transition(.scale.combined(with: .opacity))
                    .zIndex(3)
            }

            
            if vm.isShowingPageChat {
                PageChatView(vm: vm, isShowing: $vm.isShowingPageChat)
                    .transition(.scale.combined(with: .opacity))
                    .zIndex(3)
            }

            
            if vm.isShowingSecurityStatus {
                SecurityStatusView(vm: vm, isShowing: $vm.isShowingSecurityStatus)
                    .transition(.scale.combined(with: .opacity))
                    .zIndex(3)
            }
            
            
            if vm.isShowingHelp {
                HelpView(vm: vm, isShowing: $vm.isShowingHelp)
                    .transition(.scale.combined(with: .opacity))
                    .zIndex(3)
            }
            
            
            if vm.showSettings {
                SettingsView(vm: vm)
                    .transition(.scale.combined(with: .opacity))
                    .zIndex(3)
            }
            
            





        }
        .overlay(alignment: .topLeading) {
            keyboardShortcutButtons
        }
        .preferredColorScheme(.dark)
        .simultaneousGesture(
            DragGesture(minimumDistance: 60)
                .onEnded { value in
                    guard abs(value.translation.width) > abs(value.translation.height),
                          abs(value.translation.width) > 120 else { return }
                    if value.translation.width < 0 {
                        vm.switchSpaceRelative(offset: 1)
                    } else {
                        vm.switchSpaceRelative(offset: -1)
                    }
                }
        )
    }
    
    private var keyboardShortcutButtons: some View {
        Group {
            Button("New Tab") { vm.addNewTab() }
                .keyboardShortcut("t", modifiers: [.command])
            Button("Focus Omnibox") { vm.openOmniboxForCurrentTab() }
                .keyboardShortcut("l", modifiers: [.command])
            Button("Focus Omnibox") { vm.openOmniboxForCurrentTab() }
                .keyboardShortcut("k", modifiers: [.command])
        }
        .frame(width: 0, height: 0)
        .opacity(0.001)
    }
}

struct HelpView: View {
    @ObservedObject var vm: BrowserViewModel
    @Binding var isShowing: Bool
    
    var body: some View {
        VStack(spacing: 0) {
            
            HStack {
                Image(systemName: "questionmark.circle.fill")
                    .foregroundColor(.blue)
                Text("Browser Commands")
                    .font(.headline)
                    .fontWeight(.semibold)
                
                Spacer()
                
                Button(action: { isShowing = false }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.gray)
                }
                .buttonStyle(.plain)
            }
            .padding()
            .background(Color(red: 40/255, green: 45/255, blue: 55/255))
            
            Divider()
            
            
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(vm.availableCommands) { command in
                        HStack(alignment: .top, spacing: 16) {
                            Text("•")
                                .foregroundColor(.blue)
                                .fontWeight(.bold)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text(command.trigger)
                                    .font(.system(.body, design: .monospaced))
                                    .foregroundColor(.white)
                                    .fontWeight(.medium)
                                
                                Text(command.description)
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                            
                            Spacer()
                        }
                        .padding(.horizontal)
                    }
                    
                    Divider()
                        .padding(.vertical)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Search Shortcuts")
                            .font(.headline)
                            .foregroundColor(.white)
                        
                        ForEach(vm.customSearchShortcuts.sorted(by: <), id: \.key) { key, value in
                            HStack(spacing: 12) {
                                Text(key)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundColor(.orange)
                                    .frame(width: 40, alignment: .leading)
                                
                                Text(value)
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.vertical)
            }
            
            
            Divider()
            
            HStack {
                Text("Type any command in the omnibox and press Enter")
                    .font(.caption)
                    .foregroundColor(.gray)
                
                Spacer()
                
                Button("Close") {
                    isShowing = false
                }
            }
            .padding()
        }
        .frame(width: 500, height: 400)
        .haloGlass(
            cornerRadius: 16,
            tint: (vm.activeSpace?.themeColor ?? .blue).opacity(0.25)
        )
        .shadow(radius: 20)
    }
}


struct TLDRView: View {
    @ObservedObject var vm: BrowserViewModel
    @Binding var isShowing: Bool
    @State private var summaryText: String = ""
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?
    @State private var dragOffset: CGSize = .zero
    @State private var windowOffset: CGSize = .zero
    
    var body: some View {
        VStack(spacing: 0) {
            
            HStack {
                Image(systemName: "text.bubble.fill")
                    .foregroundColor(.blue)
                Text("Page Summary")
                    .font(.headline)
                    .fontWeight(.semibold)
                
                Spacer()
                
                Button(action: {
                    isShowing = false
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.gray)
                }
                .buttonStyle(.plain)
            }
            .padding()
            .background(Color(red: 40/255, green: 45/255, blue: 55/255))
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .onChanged { value in
                        dragOffset = value.translation
                    }
                    .onEnded { value in
                        windowOffset.width += value.translation.width
                        windowOffset.height += value.translation.height
                        dragOffset = .zero
                    }
            )
            
            Divider()
            
            
            if isLoading {
                VStack(spacing: 20) {
                    ProgressView()
                        .scaleEffect(1.2)
                    Text("Analyzing page content...")
                        .foregroundColor(.gray)
                }
                .frame(maxHeight: .infinity)
            } else if let error = errorMessage {
                VStack(spacing: 20) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.largeTitle)
                        .foregroundColor(.yellow)
                    Text(error)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    Text(summaryText)
                        .font(.system(size: 14))
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            
            
            Divider()
            
            HStack {
                Button(action: {
                    UIPasteboard.general.string = summaryText
                    
                }) {
                    Label("Copy", systemImage: "doc.on.doc")
                }
                .disabled(summaryText.isEmpty)

                Button(action: {
                    vm.isShowingPageChat = true
                }) {
                    Label("Chat", systemImage: "bubble.left.and.bubble.right")
                }
                
                Spacer()
                
                Button("Close") {
                    isShowing = false
                }
                .keyboardShortcut(.escape, modifiers: [])
            }
            .padding()
        }
        .frame(width: 600, height: 500)
        .haloGlass(
            cornerRadius: 16,
            tint: (vm.activeSpace?.themeColor ?? .blue).opacity(0.25)
        )
        .shadow(radius: 20)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.blue.opacity(0.3), lineWidth: 1)
        )
        .offset(
            x: windowOffset.width + dragOffset.width,
            y: windowOffset.height + dragOffset.height
        )
        .onAppear {
            generateSummary()
        }
    }
    
    private func generateSummary() {
        isLoading = true
        errorMessage = nil

        
        vm.extractReadableContent { content in
            Task { @MainActor in
                if content.isEmpty || content.contains("Failed to extract") {
                    errorMessage = "Could not extract content from this page."
                    isLoading = false
                    return
                }
                
                do {
                    summaryText = try await vm.generateSummary(from: content)
                    isLoading = false
                } catch {
                    errorMessage = error.localizedDescription
                    isLoading = false
                }
            }
        }
    }
}

struct PageChatView: View {
    @ObservedObject var vm: BrowserViewModel
    @Binding var isShowing: Bool
    @State private var inputText: String = ""
    @State private var dragOffset: CGSize = .zero
    @State private var windowOffset: CGSize = .zero

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .foregroundColor(.green)
                Text("Chat With Page")
                    .font(.headline)
                    .fontWeight(.semibold)

                Spacer()

                Button(action: { isShowing = false }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.gray)
                }
                .buttonStyle(.plain)
            }
            .padding()
            .background(Color(red: 40/255, green: 45/255, blue: 55/255))
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .onChanged { value in
                        dragOffset = value.translation
                    }
                    .onEnded { value in
                        windowOffset.width += value.translation.width
                        windowOffset.height += value.translation.height
                        dragOffset = .zero
                    }
            )

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(vm.pageChatMessages) { message in
                            ChatBubbleView(message: message)
                        }

                        if vm.isPageChatProcessing {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("Thinking...")
                                    .foregroundColor(.gray)
                            }
                            .padding(.horizontal)
                        }
                    }
                    .padding(.vertical)
                }
                .onChange(of: vm.pageChatMessages.count) { _ in
                    if let last = vm.pageChatMessages.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }

            Divider()

            HStack(spacing: 12) {
                TextField("Ask about this page...", text: $inputText)
                    .textFieldStyle(.plain)
                    .padding(10)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(8)
                    .onSubmit {
                        sendMessage()
                    }

                Button("Send") {
                    sendMessage()
                }
                .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.isPageChatProcessing)
                .buttonStyle(.borderedProminent)
            }
            .padding()
        }
        .frame(width: 560, height: 520)
        .haloGlass(
            cornerRadius: 16,
            tint: (vm.activeSpace?.themeColor ?? .blue).opacity(0.25)
        )
        .shadow(radius: 20)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.green.opacity(0.3), lineWidth: 1)
        )
        .offset(
            x: windowOffset.width + dragOffset.width,
            y: windowOffset.height + dragOffset.height
        )
    }

    private func sendMessage() {
        let message = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else { return }
        inputText = ""
        Task { @MainActor in
            await vm.sendPageChatMessage(message)
        }
    }
}

struct ChatBubbleView: View {
    let message: ChatMessage

    var body: some View {
        HStack {
            if message.role == .assistant {
                content
                Spacer(minLength: 40)
            } else {
                Spacer(minLength: 40)
                content
            }
        }
        .padding(.horizontal)
        .id(message.id)
    }

    private var content: some View {
        Text(message.text)
            .font(.system(size: 14))
            .padding(10)
            .background(bubbleColor)
            .foregroundColor(.white)
            .cornerRadius(10)
            .frame(maxWidth: 340, alignment: message.role == .assistant ? .leading : .trailing)
    }

    private var bubbleColor: Color {
        switch message.role {
        case .assistant:
            return Color.white.opacity(0.12)
        case .user:
            return Color.green.opacity(0.35)
        }
    }
}

struct SecurityStatusView: View {
    @ObservedObject var vm: BrowserViewModel
    @Binding var isShowing: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: vm.isSecureConnection ? "lock.fill" : "exclamationmark.triangle.fill")
                    .foregroundColor(vm.isSecureConnection ? .green : .yellow)
                Text("Connection & Privacy")
                    .font(.headline)
                    .fontWeight(.semibold)

                Spacer()

                Button(action: { isShowing = false }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.gray)
                }
                .buttonStyle(.plain)
            }
            .padding()
            .background(Color(red: 40/255, green: 45/255, blue: 55/255))

            Divider()

            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Image(systemName: vm.isSecureConnection ? "lock.shield" : "exclamationmark.shield")
                        .font(.title2)
                        .foregroundColor(vm.isSecureConnection ? .green : .yellow)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(vm.currentHost)
                            .font(.system(size: 15, weight: .semibold))
                        Text(vm.isSecureConnection ? "Secure HTTPS connection" : "Connection is not secure")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Ad Blocking")
                        .font(.subheadline).bold()
                    Text("Level: \(vm.adBlockLevel.rawValue)")
                        .font(.caption)
                        .foregroundColor(.gray)
                    Text("Active block rules: \(AdBlockManager.shared.ruleCount(for: vm.adBlockLevel))")
                        .font(.caption)
                        .foregroundColor(.gray)
                }

                if vm.adBlockLevel != .off {
                    if vm.isAdBlockDisabledForCurrentHost() {
                        Text("Ad blocking is disabled for this site.")
                            .font(.caption)
                            .foregroundColor(.orange)
                        Button("Enable for this site") {
                            vm.setAdBlockDisabledForCurrentHost(false)
                        }
                        .buttonStyle(.bordered)
                    } else {
                        Text("Ad blocking may break some sites. Disable it if this page looks broken.")
                            .font(.caption)
                            .foregroundColor(.orange)
                        Button("Disable for this site") {
                            vm.setAdBlockDisabledForCurrentHost(true)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            .padding()

            Divider()

            HStack {
                Spacer()
                Button("Close") {
                    isShowing = false
                }
                .keyboardShortcut(.escape, modifiers: [])
            }
            .padding()
        }
        .frame(width: 420, height: 360)
        .haloGlass(
            cornerRadius: 16,
            tint: (vm.activeSpace?.themeColor ?? .blue).opacity(0.2)
        )
        .shadow(radius: 20)
    }
}

extension Space {
    var themeColor: Color {
        Color(hex: accentHex)
    }
}


extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default: (a, r, g, b) = (1, 1, 1, 0)
        }
        self.init(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: Double(a) / 255)
    }
}

extension Color {
    func toHex() -> String? {
        
#if canImport(UIKit)
        let uiColor = UIColor(self)
#elseif canImport(AppKit)
        let uiColor = NSColor(self)
#endif
        
        
        guard let components = uiColor.cgColor.components, components.count >= 3 else {
            return nil
        }
        
        let r = Float(components[0])
        let g = Float(components[1])
        let b = Float(components[2])
        
        
        return String(format: "#%02lX%02lX%02lX",
                      lroundf(r * 255),
                      lroundf(g * 255),
                      lroundf(b * 255))
    }
}

extension View {
    @ViewBuilder
    func haloGlass(cornerRadius: CGFloat, tint: Color, isInteractive: Bool = false) -> some View {
        if #available(iOS 18.0, macOS 15.0, *) {
            if isInteractive {
                self.glassEffect(
                    .regular.tint(tint).interactive(),
                    in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                )
            } else {
                self.glassEffect(
                    .regular.tint(tint),
                    in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                )
            }
        } else {
            self
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }
}

#if canImport(AppKit)
import AppKit
extension NSTextField {
    open override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        if result {
            
            DispatchQueue.main.async {
                self.currentEditor()?.selectAll(nil)
            }
        }
        return result
    }
}
#elseif canImport(UIKit)
import UIKit
extension UITextField {
    open override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        if result {
            self.selectAll(nil)
        }
        return result
    }
}
#endif

import WebKit

class AdBlockManager {
    static let shared = AdBlockManager()
    private var lastRuleCountByLevel: [AdBlockLevel: Int] = [:]
    
    
    
    private let youTubeAdBlockScript = """
    setInterval(() => {
        const skipBtn = document.querySelector('.ytp-ad-skip-button');
        const adOverlay = document.querySelector('.ytp-ad-module');
        const video = document.querySelector('video');
        
        if (adOverlay && adOverlay.innerHTML !== "") {
            
            if (skipBtn) { skipBtn.click(); }
            
            
            if (video) {
                video.playbackRate = 16.0;
                video.muted = true; 
            }
        }
    }, 500);
    """
    
    
    func compileRules(for level: AdBlockLevel, completion: @escaping (WKContentRuleList?) -> Void) {
        if level == .off {
            completion(nil)
            return
        }
        
        let rules = generateRules(for: level)
        lastRuleCountByLevel[level] = rules.count
        let jsonString = jsonStringFromRules(rules)
        
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "BrowserBlocker_\(level.rawValue)",
            encodedContentRuleList: jsonString
        ) { ruleList, error in
            if let error = error {
                print("Rule compilation error: \(error)")
                completion(nil)
            } else {
                completion(ruleList)
            }
        }
    }

    func ruleCount(for level: AdBlockLevel) -> Int {
        lastRuleCountByLevel[level] ?? 0
    }
    
    func getYouTubeScript(for level: AdBlockLevel) -> WKUserScript? {
        
        guard level != .off else { return nil }
        
        return WKUserScript(
            source: youTubeAdBlockScript,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: false
        )
    }
    
    
    
    private func generateRules(for level: AdBlockLevel) -> [[String: Any]] {
        var rules: [[String: Any]] = []
        
        
        let trackers = ["google-analytics.com", "doubleclick.net", "facebook.net", "scorecardresearch.com"]
        for domain in trackers {
            rules.append(createBlockRule(trigger: ["url-filter": ".*\(domain).*"]))
        }
        
        
        if level == .balanced || level == .extreme {
            let adServers = ["googlesyndication.com", "adnxs.com", "criteo.com", "pubmatic.com", "taboola.com", "outbrain.com"]
            for domain in adServers {
                rules.append(createBlockRule(trigger: ["url-filter": ".*\(domain).*"]))
            }
            
            rules.append(createHideRule(selector: ".ad-banner, .advertisement, #google_ads_frame"))
        }
        
        
        if level == .extreme {
            
            rules.append([
                "trigger": [
                    "url-filter": ".*",
                    "resource-type": ["image", "script", "popup"],
                    "load-type": ["third-party"]
                ],
                "action": ["type": "block"]
            ])
            rules.append(createHideRule(selector: ".cookie-consent, .newsletter-signup"))
        }
        
        return rules
    }

    private func jsonStringFromRules(_ rules: [[String: Any]]) -> String {
        let data = try? JSONSerialization.data(withJSONObject: rules, options: [])
        return String(data: data ?? Data(), encoding: .utf8) ?? "[]"
    }
    
    
    private func createBlockRule(trigger: [String: Any]) -> [String: Any] {
        return ["trigger": trigger, "action": ["type": "block"]]
    }
    
    private func createHideRule(selector: String) -> [String: Any] {
        return [
            "trigger": ["url-filter": ".*"],
            "action": ["type": "css-display-none", "selector": selector]
        ]
    }
}
import SwiftUI

@main
struct MyApp: App {
    
    let latestGoogleUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/144.0.0.0 Safari/537.36"
    
    init() {
        
        
        UserDefaults.standard.register(defaults: ["UserAgent": latestGoogleUA])
        
        
        print("Global User-Agent registered: \(latestGoogleUA)")
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

#Preview {
    ContentView()
}
