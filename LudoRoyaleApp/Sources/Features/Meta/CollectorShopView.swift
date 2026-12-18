import SwiftUI
import LudoCore

/// Brand-new Collector Shop (`StoreServiceProtocol` -> `FreePreviewStoreService` in v1).
/// Every VIP Pass, Season Pass, Coin Vault, Gem Pack, Undo Bundle, and Super Emoji Pack unlocks
/// immediately for `$0` in v1 with full arcade celebration UX, ready for v2 StoreKit 2 swap.
struct CollectorShopView: View {
    @Environment(\.dismiss) private var dismiss

    let coordinator: AppCoordinator
    @State private var products: [StoreProduct] = FreePreviewStoreService.defaultCatalog
    @State private var toastMessage: String?

    var body: some View {
        ArcadeModalShell(
            title: "ROYAL COLLECTOR SHOP",
            subtitle: coordinator.storeService.isFreePreviewMode
                ? "v1 Free Preview Mode — Unlock Everything for $0"
                : "Official Royal Treasury",
            onClose: {
                coordinator.audio.playUITap()
                dismiss()
            }
        ) {
            ZStack(alignment: .bottom) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        if coordinator.storeService.isFreePreviewMode {
                            HStack(spacing: 8) {
                                Image(systemName: "gift.fill")
                                    .foregroundStyle(ArcadePalette.goldBright)
                                Text("FREE PREVIEW ACTIVE: Tap any bundle or VIP Pass below to claim instantly for $0!")
                                    .font(ArcadeFont.bold(11))
                                    .foregroundStyle(.white)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(ArcadePalette.emeraldButton.bottom.opacity(0.42), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(ArcadePalette.emeraldButton.top, lineWidth: 1.4))
                        }

                        ForEach(products) { product in
                            shopProductCard(product)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 32)
                }

                if let toastMessage {
                    Text(toastMessage)
                        .font(ArcadeFont.display(15))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(ArcadePalette.goldBright, in: Capsule())
                        .shadow(color: .black.opacity(0.55), radius: 8, x: 0, y: 4)
                        .padding(.bottom, 20)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .task {
            products = await coordinator.storeService.catalog()
        }
    }

    private func shopProductCard(_ product: StoreProduct) -> some View {
        let isOwnedPass = product.grantPassId.map { coordinator.profileStore.profile.ownedPassIds.contains($0) } ?? false

        return ArcadeVelvetCard(
            topColor: cardTopColor(for: product.kind),
            bottomColor: ArcadePalette.plumCard,
            borderWidth: 2.0,
            cornerRadius: 20,
            shineEnabled: product.kind == .vipKingPass || product.kind == .seasonPassPremium
        ) {
            HStack(spacing: 12) {
                Image(iconAsset(for: product.kind))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 58, height: 58)
                    .shadow(color: .black.opacity(0.45), radius: 4, x: 0, y: 3)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(product.title)
                            .font(ArcadeFont.display(16))
                            .foregroundStyle(ArcadePalette.goldLight)
                            .lineLimit(1)
                        if let badge = product.badgeText {
                            Text(badge)
                                .font(ArcadeFont.extraBold(8))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(ArcadePalette.rubyButton.top, in: Capsule())
                        }
                    }

                    Text(product.subtitle)
                        .font(ArcadeFont.bold(10.5))
                        .foregroundStyle(.white.opacity(0.84))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                ArcadeButton3D(
                    title: isOwnedPass ? "ACTIVE" : (coordinator.storeService.isFreePreviewMode ? "FREE" : product.referencePriceLabel),
                    ramp: isOwnedPass ? ArcadePalette.amethystButton : ArcadePalette.emeraldButton,
                    height: 40,
                    cornerRadius: 12,
                    shineEnabled: !isOwnedPass,
                    fontSize: 13
                ) {
                    Task {
                        if let _ = await coordinator.purchaseStoreProduct(product) {
                            withAnimation(AnimationTimingSpec.backOutPop) {
                                toastMessage = "UNLOCKED \(product.title)!"
                            }
                            try? await Task.sleep(for: .milliseconds(1800))
                            withAnimation { toastMessage = nil }
                        }
                    }
                }
                .frame(width: 84)
            }
            .padding(12)
        }
    }

    private func iconAsset(for kind: StoreProductKind) -> String {
        switch kind {
        case .coinBundle:        return "arcade_coin_pile"
        case .gemBundle:         return "arcade_gem_cluster"
        case .vipKnightPass, .vipKingPass, .seasonPassPremium: return "arcade_royal_crown"
        case .chestInstantOpen:  return "arcade_chest_gold"
        case .superEmojiPack:    return "arcade_lucky_wheel"
        case .specialUndoPack:   return "arcade_mode_1on1"
        case .cosmeticUnlock:    return "arcade_chest_titan"
        }
    }

    private func cardTopColor(for kind: StoreProductKind) -> Color {
        switch kind {
        case .vipKingPass, .seasonPassPremium: return ArcadePalette.plumMagenta
        case .gemBundle: return Color(red: 0.10, green: 0.36, blue: 0.62)
        case .coinBundle: return Color(red: 0.56, green: 0.34, blue: 0.08)
        default: return ArcadePalette.plumElevated
        }
    }
}
