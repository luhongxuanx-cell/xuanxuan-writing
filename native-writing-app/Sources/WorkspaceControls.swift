import SwiftUI

struct ChapterRow: View {
    @EnvironmentObject var store: AppStore
    let chapter: Chapter

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(chapter.numberLabel).font(.caption.weight(.semibold))
                .foregroundColor(store.theme.mutedText).frame(width: 24, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(chapter.displayTitle).font(.callout.weight(.semibold))
                    .foregroundColor(store.theme.primaryText).lineLimit(1)
                HStack(spacing: 8) {
                    Text("\(chapter.wordCount) 字")
                    Text(statusLabels[chapter.meta.status] ?? "待补")
                }.font(.caption).foregroundColor(store.theme.secondaryText)
            }
            Spacer()
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 7)
        .background(isSelected ? store.theme.selectedBackground.opacity(0.62) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
    private var isSelected: Bool { store.selectedChapter?.id == chapter.id }
}

struct RelatedDocRow: View {
    @EnvironmentObject var store: AppStore
    let doc: RelatedDoc

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    RelatedKindBadge(kind: doc.fileKind)
                    Text(doc.title).font(.callout.weight(.semibold))
                        .foregroundColor(store.theme.primaryText).lineLimit(1)
                }
                HStack {
                    Text("\(doc.wordCount) 字")
                    Text(doc.relativePath).lineLimit(1)
                }.font(.caption).foregroundColor(store.theme.secondaryText)
            }.contentShape(Rectangle()).onTapGesture { store.selectRelatedDoc(doc) }
            Spacer()
            Button("参照") { store.openRelatedReference(doc) }.font(.caption.weight(.semibold)).buttonStyle(.plain)
                .foregroundColor(store.theme.accent)
        }.frame(maxWidth: .infinity).padding(.horizontal, 8).padding(.vertical, 7)
        .background(isSelected ? store.theme.selectedBackground.opacity(0.62) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
    private var isSelected: Bool { store.selectedRelatedDoc?.id == doc.id }
}

struct RelatedKindBadge: View {
    @EnvironmentObject var store: AppStore
    let kind: RelatedDocKind

    var body: some View {
        Text(kind.badge).font(.caption2.weight(.bold))
            .foregroundColor(kind == .text ? store.theme.accent : store.theme.secondaryText)
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(store.theme.cardBackground.opacity(0.72))
            .outlined(radius: 5, color: store.theme.border.opacity(0.65))
    }
}

struct InfoRow: View {
    @EnvironmentObject var store: AppStore
    let title: String
    let value: String

    init(_ title: String, _ value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        HStack {
            Text(title).foregroundColor(store.theme.secondaryText)
            Spacer()
            Text(value).foregroundColor(store.theme.primaryText).lineLimit(2)
        }.font(.caption)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @EnvironmentObject var store: AppStore

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.padding(.horizontal, 12).padding(.vertical, 7)
            .background(configuration.isPressed ? store.theme.accent.opacity(0.8) : store.theme.accent)
            .foregroundColor(.white).clipShape(RoundedRectangle(cornerRadius: 9))
    }
}

struct QuietButtonStyle: ButtonStyle {
    @EnvironmentObject var store: AppStore
    @Environment(\.isEnabled) private var isEnabled
    var destructive = false

    func makeBody(configuration: Configuration) -> some View {
        let theme = store.theme
        let label = destructive ? (isEnabled ? Color.red : theme.mutedText) : theme.primaryText
        let pressed = destructive ? Color.red.opacity(0.14) : theme.selectedBackground.opacity(0.65)
        let line = destructive && isEnabled ? Color.red.opacity(0.35) : theme.border.opacity(0.62)
        return configuration.label.padding(.horizontal, 10).padding(.vertical, 6).foregroundColor(label)
            .background(configuration.isPressed ? pressed : theme.cardBackground.opacity(0.72))
            .outlined(radius: 9, color: line)
    }
}

extension View {

    func outlined(radius: CGFloat, color: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        return overlay(shape.stroke(color)).clipShape(shape)
    }
}
