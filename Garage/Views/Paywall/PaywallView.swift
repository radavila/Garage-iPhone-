import StoreKit
import SwiftUI

enum PaywallPlan: String, CaseIterable, Identifiable {
    case monthly
    case lifetime

    var id: String { rawValue }

    var product: SweatBuddyProduct {
        switch self {
        case .monthly: return .monthly
        case .lifetime: return .lifetime
        }
    }
}

/// Paywall sheet. One orange focal card, two plan cards, restore, Terms, and Privacy.
struct PaywallView: View {
    @ObservedObject var entitlements: EntitlementManager
    @Environment(\.dismiss) private var dismiss
    @State private var selected: PaywallPlan = .lifetime

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    GarageWordmark()
                        .frame(maxWidth: .infinity)

                    Text(headline)
                        .font(GarageTheme.display(30, weight: .heavy))
                        .foregroundStyle(GarageTheme.primaryText)
                        .tracking(0.4)
                        .fixedSize(horizontal: false, vertical: true)

                    focalCard

                    HStack(alignment: .top, spacing: 12) {
                        planCard(.monthly)
                        planCard(.lifetime)
                    }

                    GaragePrimaryButton(title: ctaTitle) {
                        Task { await entitlements.purchase(selected.product) }
                    }
                    .disabled(entitlements.isBusy)
                    .opacity(entitlements.isBusy ? 0.6 : 1)
                    .accessibilityIdentifier("paywall-cta")

                    GarageGhostButton(title: "Restore Purchases") {
                        Task { await entitlements.restore() }
                    }
                    .disabled(entitlements.isBusy)
                    .accessibilityIdentifier("paywall-restore")

                    if let error = entitlements.purchaseError {
                        Text(error)
                            .font(GarageTheme.body(13))
                            .foregroundStyle(GarageTheme.accentBright)
                    }

                    disclosure

                    HStack(spacing: 16) {
                        Link("Terms", destination: SweatBuddyLinks.terms)
                        Link("Privacy", destination: SweatBuddyLinks.privacy)
                    }
                    .font(GarageTheme.body(13, weight: .semibold))
                    .foregroundStyle(GarageTheme.accentBright)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 36)
            }
            .garageScreen()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        entitlements.dismissPaywall()
                        dismiss()
                    }
                    .foregroundStyle(GarageTheme.primaryText)
                }
            }
        }
        .task {
            await entitlements.loadProducts()
        }
        .onChange(of: entitlements.isPaid) { _, paid in
            if paid {
                entitlements.dismissPaywall()
                dismiss()
            }
        }
    }

    private var headline: String {
        switch entitlements.paywallFeature {
        case .progress: return "UNLOCK PROGRESS"
        case .multiGym: return "ADD MORE GYMS"
        case .mondayReview: return "UNLOCK MONDAY REVIEW"
        case .limitationFlags: return "UNLOCK LIMITATION FLAGS"
        case .conditioningTimers: return "UNLOCK TIMERS"
        case nil: return "UNLOCK SWEAT BUDDY"
        }
    }

    private var ctaTitle: String {
        switch selected {
        case .monthly: return "Continue · Monthly"
        case .lifetime: return "Continue · Lifetime"
        }
    }

    private var focalCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(selected == .lifetime ? "SWEAT BUDDY LIFETIME" : "MONTHLY")
                .font(GarageTheme.display(22, weight: .heavy))
                .foregroundStyle(.white)
            Text(selected == .lifetime
                 ? "One payment. Paid features stay unlocked forever."
                 : "Auto-renews every month until you cancel.")
                .font(GarageTheme.body(14))
                .foregroundStyle(.white.opacity(0.9))
            Text(entitlements.priceText(for: selected.product))
                .font(GarageTheme.display(28, weight: .heavy))
                .foregroundStyle(.white)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: GarageTheme.cardRadius, style: .continuous)
                .fill(GarageTheme.accent)
        )
        .accessibilityIdentifier("paywall-focal")
    }

    private func planCard(_ plan: PaywallPlan) -> some View {
        let selectedPlan = selected == plan
        return Button {
            selected = plan
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(plan == .monthly ? "MONTHLY" : "LIFETIME")
                    .font(GarageTheme.display(18, weight: .heavy))
                    .foregroundStyle(selectedPlan ? GarageTheme.accentBright : GarageTheme.primaryText)
                if plan == .monthly {
                    Text("\(entitlements.priceText(for: .monthly))")
                        .font(GarageTheme.body(14, weight: .semibold))
                        .foregroundStyle(GarageTheme.primaryText)
                    Text("Cancel any time")
                        .font(GarageTheme.body(12))
                        .foregroundStyle(GarageTheme.secondaryText)
                } else {
                    Text("Sweat Buddy Lifetime")
                        .font(GarageTheme.body(13, weight: .semibold))
                        .foregroundStyle(GarageTheme.primaryText)
                    Text("\(entitlements.priceText(for: .lifetime)) one-time")
                        .font(GarageTheme.body(13))
                        .foregroundStyle(GarageTheme.primaryText)
                    Text("Pays for itself in under 11 months")
                        .font(GarageTheme.body(12))
                        .foregroundStyle(GarageTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: GarageTheme.cardRadius, style: .continuous)
                    .fill(selectedPlan ? GarageTheme.accent.opacity(0.18) : GarageTheme.cardFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: GarageTheme.cardRadius, style: .continuous)
                            .stroke(selectedPlan ? GarageTheme.accent : GarageTheme.cardBorder, lineWidth: selectedPlan ? 2 : 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(plan == .monthly ? "paywall-plan-monthly" : "paywall-plan-lifetime")
        .accessibilityAddTraits(selectedPlan ? .isSelected : [])
    }

    private var disclosure: some View {
        Text("Monthly is $28 per month and renews automatically until you cancel in Apple ID settings at least 24 hours before the period ends. Sweat Buddy Lifetime is a $300 one-time purchase and does not renew. Payment is charged to your Apple ID.")
            .font(GarageTheme.body(12))
            .foregroundStyle(GarageTheme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct LockedFeatureCard: View {
    let feature: PaidFeature
    var action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "lock.fill")
                    .foregroundStyle(GarageTheme.accentBright)
                Text(feature.lockTitle.uppercased())
                    .font(GarageTheme.display(22, weight: .heavy))
                    .foregroundStyle(GarageTheme.primaryText)
            }
            Text(feature.lockMessage)
                .font(GarageTheme.body(14))
                .foregroundStyle(GarageTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            GaragePrimaryButton(title: "See plans", action: action)
                .accessibilityIdentifier("unlock-\(feature.rawValue)")
        }
        .padding(18)
        .garageCard()
    }
}

struct MembershipSection: View {
    @ObservedObject var entitlements: EntitlementManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Membership")
                .font(.headline)
                .foregroundStyle(GarageTheme.primaryText)
            Text(statusLine)
                .font(.footnote)
                .foregroundStyle(GarageTheme.secondaryText)
            if entitlements.isPaid {
                Text(entitlements.snapshot.hasLifetime ? "Sweat Buddy Lifetime is active." : "Monthly is active.")
                    .font(.caption)
                    .foregroundStyle(GarageTheme.steelBright)
            } else {
                GaragePrimaryButton(title: "See plans") {
                    entitlements.request(.progress)
                }
                .accessibilityIdentifier("more-see-plans")
            }
            GarageGhostButton(title: "Restore Purchases") {
                Task { await entitlements.restore() }
            }
            .accessibilityIdentifier("more-restore")
        }
    }

    private var statusLine: String {
        if entitlements.snapshot.hasLifetime {
            return "Lifetime = paid forever. Extra gyms, Progress, limitation flags, and Monday review stay unlocked."
        }
        if entitlements.isPaid {
            return "Monthly is paid. Extra gyms, Progress, limitation flags, and Monday review stay unlocked, including offline from the last saved entitlement."
        }
        return "Free includes one gym, the generated week, the guided session, and logging. Progress and extra gyms need Monthly or Sweat Buddy Lifetime."
    }
}
