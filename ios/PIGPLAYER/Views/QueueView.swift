import SwiftUI

/// Up Next / Queue sheet allowing the user to view, reorder, jump to, or remove queued tracks.
struct QueueView: View {
    @EnvironmentObject var audio: AudioEngineManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let _ = audio.colorTheme
        NavigationStack {
            ZStack {
                PigTheme.bgCarbon.ignoresSafeArea()

                if audio.queue.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "music.note.list")
                            .font(.system(size: 46))
                            .foregroundColor(PigTheme.textMuted)
                        Text("Fila vazia")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                        Text("Escolha uma pasta ou música na aba Pastas para começar.")
                            .font(.caption)
                            .foregroundColor(PigTheme.textSecondary)
                    }
                } else {
                    List {
                        ForEach(Array(audio.queue.enumerated()), id: \.offset) { idx, track in
                            let isCurrent = idx == audio.currentIndex
                            Button {
                                audio.playFromQueue(at: idx)
                            } label: {
                                HStack(spacing: 12) {
                                    Text(isCurrent ? "▶" : String(format: "%02d", idx + 1))
                                        .font(.system(size: 12, weight: .black, design: .monospaced))
                                        .foregroundColor(isCurrent ? PigTheme.amberGlow : PigTheme.textMuted)
                                        .frame(width: 24)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(track.title)
                                            .font(.system(size: 14.5, weight: isCurrent ? .heavy : .semibold))
                                            .foregroundColor(isCurrent ? PigTheme.amberGlow : .white)
                                            .lineLimit(1)
                                        Text(track.folderName)
                                            .font(.system(size: 11.5))
                                            .foregroundColor(PigTheme.textSecondary)
                                            .lineLimit(1)
                                    }

                                    Spacer()

                                    if isCurrent {
                                        Text("TOCANDO")
                                            .font(.system(size: 9.5, weight: .black, design: .rounded))
                                            .foregroundColor(.black)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Capsule().fill(PigTheme.fireGradient))
                                    }
                                }
                                .padding(.vertical, 3)
                            }
                            .listRowBackground(isCurrent ? PigTheme.fireOrange.opacity(0.16) : PigTheme.bgElevated)
                            .listRowSeparatorTint(PigTheme.borderSubtle)
                        }
                        .onDelete { offsets in
                            audio.removeFromQueue(at: offsets)
                        }
                        .onMove { from, to in
                            audio.moveQueueItems(from: from, to: to)
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Fila de Reprodução (\(audio.queue.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    EditButton()
                        .foregroundColor(PigTheme.amberGlow)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fechar") { dismiss() }
                        .fontWeight(.bold)
                        .foregroundColor(PigTheme.amberGlow)
                }
            }
        }
        .tint(PigTheme.amberGlow)
    }
}
