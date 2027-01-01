import SwiftUI

struct DrinkRowView: View {
    let entry: DrinkEntry
    @State private var showingEditSheet = false
    @State private var showingShareSheet = false

    private var accentColor: Color {
        if let edition = entry.specialEdition {
            return edition.toBadge().rarity.color
        }
        return entry.brand.color
    }

    private var iconGradient: LinearGradient {
        if entry.specialEdition != nil {
            // Use solid color for special editions
            return LinearGradient(colors: [accentColor, accentColor], startPoint: .top, endPoint: .bottom)
        }
        return entry.brand.iconGradient
    }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(entry.brand.cardGradient)
                    .frame(width: 48, height: 48)

                DrinkIconView(drinkType: entry.type, specialEdition: entry.specialEdition, size: DrinkIconSize.md)
                    .foregroundStyle(iconGradient)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.type.displayName)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(.dietCokeCharcoal)

                    // Brand badge
                    Text(entry.brand.isRegularCoke ? "Regular Coke" : entry.brand.shortName)
                        .font(.system(size: 9, weight: .bold))
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(entry.brand.iconGradient)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(entry.brand.lightColor)
                        .clipShape(Capsule())

                    if let edition = entry.specialEdition {
                        Text(edition.displayName)
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundColor(edition.toBadge().rarity.color)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(edition.toBadge().rarity.color.opacity(0.15))
                            .clipShape(Capsule())
                    }

                    if let code = entry.stateCode, let can = StateCan.byCode[code] {
                        HStack(spacing: 3) {
                            Image(systemName: can.icon)
                                .font(.system(size: 9, weight: .semibold))
                            Text(can.name)
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundColor(.dietCokeRed)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.dietCokeRed.opacity(0.12))
                        .clipShape(Capsule())
                    }
                }

                HStack(spacing: 6) {
                    Text(entry.formattedTime)
                        .font(.caption)
                        .foregroundColor(.dietCokeDarkSilver)

                    Text("•")
                        .font(.caption)
                        .foregroundColor(.dietCokeDarkSilver)

                    HStack(spacing: 2) {
                        Text(Volume.drink(entry.ounces))
                            .font(.caption)
                            .foregroundColor(.dietCokeDarkSilver)

                        if entry.hasCustomOunces {
                            Text("*")
                                .font(.caption)
                                .foregroundColor(.dietCokeRed)
                        }
                    }

                    if entry.brand.isRegularCoke {
                        Text("•")
                            .font(.caption)
                            .foregroundColor(.dietCokeDarkSilver)

                        Text("didn't count")
                            .font(.caption)
                            .foregroundColor(.dietCokeDarkSilver)
                            .lineLimit(1)
                            .fixedSize()
                    }

                    if let rating = entry.rating {
                        Text("•")
                            .font(.caption)
                            .foregroundColor(.dietCokeDarkSilver)

                        HStack(spacing: 2) {
                            Image(systemName: rating.icon)
                                .font(.caption2)
                            Text(rating.displayName)
                                .font(.caption)
                        }
                        .foregroundColor(rating.color)
                    }

                    if let place = entry.placeName {
                        Text("•")
                            .font(.caption)
                            .foregroundColor(.dietCokeDarkSilver)

                        Label(place, systemImage: "mappin")
                            .labelStyle(.titleAndIcon)
                            .font(.caption)
                            .foregroundColor(.dietCokeDarkSilver)
                            .lineLimit(1)
                    }

                    if let note = entry.note, !note.isEmpty {
                        Text("•")
                            .font(.caption)
                            .foregroundColor(.dietCokeDarkSilver)

                        Text(note)
                            .font(.caption)
                            .foregroundColor(.dietCokeDarkSilver)
                            .lineLimit(1)
                    }

                    if entry.hasPhoto {
                        Text("•")
                            .font(.caption)
                            .foregroundColor(.dietCokeDarkSilver)

                        Image(systemName: "camera.fill")
                            .font(.caption2)
                            .foregroundColor(.dietCokeRed)
                    }
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundColor(.dietCokeSilver)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture {
            showingEditSheet = true
        }
        .sheet(isPresented: $showingEditSheet) {
            EditEntrySheet(entry: entry)
        }
        .entryShareActions(entry: entry, isSharing: $showingShareSheet, onEdit: { showingEditSheet = true })
    }
}

// MARK: - Quick share

extension View {
    /// Long-press menu (Share / Edit) plus a VoiceOver "Share" action, so an
    /// entry can be shared without opening the edit sheet first.
    func entryShareActions(entry: DrinkEntry, isSharing: Binding<Bool>, onEdit: @escaping () -> Void) -> some View {
        self
            .contextMenu {
                Button {
                    isSharing.wrappedValue = true
                } label: {
                    Label(entry.hasPhoto ? "Share with Photo" : "Share", systemImage: "square.and.arrow.up")
                }
                Button(action: onEdit) {
                    Label("Edit", systemImage: "pencil")
                }
            }
            .accessibilityAction(named: "Share") { isSharing.wrappedValue = true }
            .sheet(isPresented: isSharing) {
                EntryShareSheet(entry: entry, isPresented: isSharing)
            }
    }
}

/// The share-card editor for a single entry, wherever it is opened from.
struct EntryShareSheet: View {
    let entry: DrinkEntry
    @Binding var isPresented: Bool
    @EnvironmentObject private var purchaseService: PurchaseService
    @EnvironmentObject private var activityService: ActivityFeedService
    @State private var isReady = false

    var body: some View {
        if isReady || !entry.hasPhoto || entry.sharePhoto != nil {
            SharePreviewSheet(
                content: entry,
                isPresented: $isPresented,
                isPremium: purchaseService.isPremium,
                initialTheme: .classic
            )
        } else {
            // The photo isn't on this phone: get the shared copy before opening the editor.
            ProgressView("Getting your photo from iCloud…")
                .task {
                    _ = await activityService.restoreEntryPhoto(for: entry)
                    isReady = true
                }
        }
    }
}

#Preview {
    VStack {
        DrinkRowView(entry: DrinkEntry(type: .regularCan))
        DrinkRowView(entry: DrinkEntry(type: .mcdonaldsLarge, note: "Extra ice"))
        DrinkRowView(entry: DrinkEntry(type: .chickfilaMedium))
    }
    .padding()
    .dietCokeCard()
    .padding()
}
