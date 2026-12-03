import ComposableArchitecture
import SwiftUI

/// The recipe browser, as a sheet: the sites, then the site.
struct RecipeBrowserSheet: View {
    @Bindable var store: StoreOf<RecipeBrowserFeature>

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var web = RecipeWebController()

    var body: some View {
        NavigationStack {
            ZStack {
                Backdrop(tint: theme.accent)
                if let site = store.open, let url = site.url {
                    page(site, url)
                        .transition(.opacity)
                } else {
                    sites
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? Motion.fade : Motion.spring, value: store.open)
            .navigationTitle(Text(store.open?.name ?? String(localized: L10n.recipesBrowserTitle)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if store.open != nil {
                        Button { store.send(.backToSitesTapped) } label: {
                            Label { Text(L10n.recipesBrowserSites) } icon: { Image(systemName: "chevron.left") }
                        }
                    } else {
                        Button(role: .cancel) { store.send(.closeTapped) } label: { Text(L10n.commonCancel) }
                    }
                }
            }
        }
        .task { await store.send(.task).finish() }
        .onDisappear { store.send(.readCancelled) }
        .alert($store.scope(state: \.alert, action: \.alert))
        .hostedSheet(item: $store.scope(state: \.compose, action: \.compose)) { ComposeRecipeSheet(store: $0) }
    }

    // MARK: The list of sites

    private var sites: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.stackSpacing) {
                Text(L10n.recipesBrowserIntro)
                    .font(.callout)
                    .foregroundStyle(.secondaryText)
                    .padding(.horizontal, 4)

                addSite

                if store.isLoading {
                    SkeletonList(rows: 4, height: 64)
                } else if let sites = store.sites {
                    if !sites.house.isEmpty {
                        Text(L10n.recipesBrowserOurSites).groupLabel().padding(.leading, 4).padding(.top, 8)
                        ForEach(sites.house) { site in
                            SiteCard(site: site) { store.send(.siteTapped(site)) } onRemove: {
                                store.send(.removeSiteTapped(site))
                            }
                        }
                    }
                    let suggested = sites.all.filter { !$0.isHouse }
                    if !suggested.isEmpty {
                        Text(L10n.recipesBrowserSuggested).groupLabel().padding(.leading, 4).padding(.top, 8)
                        ForEach(suggested) { site in
                            SiteCard(site: site) { store.send(.siteTapped(site)) }
                        }
                    }
                }
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.bottom, Metrics.sectionSpacing)
            .animation(Motion.spring, value: store.sites)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var addSite: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "link").foregroundStyle(.secondaryText)
                    TextField(text: $store.addText) { Text(L10n.recipesBrowserAddField) }
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit { store.send(.addSiteTapped) }
                }
                SecondaryButton(L10n.recipesBrowserAddButton, symbol: "plus") {
                    store.send(.addSiteTapped)
                }
                .disabled(!store.canAddSite)
                .opacity(store.isAdding ? 0.5 : 1)
            }
        }
    }

    // MARK: A site

    private func page(_ site: RecipeSite, _ url: URL) -> some View {
        RecipeWebView(url: url, allowedDomains: store.allowedDomains, controller: web)
            .id(site.domain)
            .ignoresSafeArea(edges: .bottom)
            .overlay(alignment: .top) { loadingBar }
            .overlay(alignment: .top) { notice }
            .safeAreaInset(edge: .bottom) { bar }
            .onChange(of: web.isLoading) { _, loading in
                // A new page: whatever was said about the last one is stale.
                if loading, store.notice != nil { store.send(.noticeDismissed) }
            }
    }

    /// The page's load, as a hairline that grows: a transform, not a layout.
    private var loadingBar: some View {
        Rectangle()
            .fill(theme.accent)
            .frame(height: 2)
            .scaleEffect(x: web.isLoading ? max(web.progress, 0.05) : 0, anchor: .leading)
            .opacity(web.isLoading ? 1 : 0)
            .animation(reduceMotion ? nil : Motion.fade, value: web.progress)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var notice: some View {
        if store.notice == .noRecipe {
            Label { Text(L10n.recipesBrowserNoRecipe).font(.subheadline.weight(.medium)) } icon: {
                Image(systemName: "text.magnifyingglass")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            .padding(.top, 10)
            .transition(.move(edge: .top).combined(with: .opacity))
            .onTapGesture { store.send(.noticeDismissed) }
            .sensoryFeedback(.warning, trigger: store.notice)
        }
    }

    private var bar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                navButton("chevron.left", L10n.commonBack, enabled: web.canGoBack) { web.goBack() }
                navButton("chevron.right", L10n.recipesBrowserForward, enabled: web.canGoForward) { web.goForward() }
                PrimaryButton(
                    L10n.recipesBrowserAddToRecipes,
                    symbol: "plus",
                    isLoading: store.isReading
                ) {
                    store.send(.readStarted)
                    guard store.pro.isPro else { return }
                    Task { store.send(.pageRead(await web.snapshot())) }
                }
                .proLocked(.recipeImport, placement: .inset)
            }
        }
        .padding(.horizontal, Metrics.screenPadding)
        .padding(.bottom, 8)
    }

    private func navButton(
        _ symbol: String, _ label: LocalizedStringResource, enabled: Bool, action: @escaping () -> Void
    ) -> some View {
        IconButton(symbol: symbol, label: label, action: action)
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.4)
    }
}

/// One site in the list: its initial in a tile, its name, its domain.
private struct SiteCard: View {
    let site: RecipeSite
    let open: () -> Void
    var onRemove: (() -> Void)?

    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 12) {
                    Text(String(site.name.prefix(1)).uppercased())
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(theme.onAccent)
                        .frame(width: 40, height: 40)
                        .background(theme.accentFill, in: .rect(cornerRadius: 12, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(site.name).font(.headline).foregroundStyle(.primary).lineLimit(1)
                        Text(site.domain).font(.footnote).foregroundStyle(.secondaryText).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if onRemove == nil {
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondaryText)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.pressable)

            if let onRemove {
                Menu {
                    Button(role: .destructive, action: onRemove) {
                        Label { Text(L10n.recipesBrowserRemoveSite) } icon: { Image(systemName: "trash") }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                        .contentShape(.rect)
                }
                .accessibilityLabel(Text(L10n.recipesBrowserRemoveSite))
            }
        }
        .padding(.horizontal, Metrics.cardPadding)
        .padding(.vertical, 10)
        .glassCard(cornerRadius: Metrics.cardRadius)
    }
}
