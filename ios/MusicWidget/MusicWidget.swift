import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct MusicWidgetBundle: WidgetBundle {
    var body: some Widget {
        MusicLiveActivityWidget()
    }
}

/// Panneau de l'écran verrouillé et de la Dynamic Island.
struct MusicLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MusicActivityAttributes.self) { context in
            LockScreenPanel(state: context.state)
                .activityBackgroundTint(Color.black.opacity(0.55))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "faxelmusic://player"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "music.note")
                        .foregroundColor(.pink)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ControlButton(action: "favorite", icon: context.state.favorite ? "heart.fill" : "heart",
                                  active: context.state.favorite)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.title)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ControlsRow(state: context.state)
                }
            } compactLeading: {
                Image(systemName: "music.note")
                    .foregroundColor(.pink)
            } compactTrailing: {
                Image(systemName: context.state.playing ? "waveform" : "pause.fill")
                    .foregroundColor(.pink)
            } minimal: {
                Image(systemName: "music.note")
                    .foregroundColor(.pink)
            }
            .widgetURL(URL(string: "faxelmusic://player"))
        }
    }
}

struct LockScreenPanel: View {
    let state: MusicActivityAttributes.ContentState

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "music.note")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Color.pink))
                VStack(alignment: .leading, spacing: 1) {
                    Text(state.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(state.artist)
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.7))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            ControlsRow(state: state)
        }
        .padding(14)
    }
}

/// Aléatoire · Précédent · Favori · Suivant · Répéter (et Lecture/Pause au centre).
struct ControlsRow: View {
    let state: MusicActivityAttributes.ContentState

    var body: some View {
        HStack {
            ControlButton(action: "shuffle", icon: "shuffle", active: state.shuffle)
            Spacer()
            ControlButton(action: "previous", icon: "backward.fill", active: false)
            Spacer()
            ControlButton(action: "favorite", icon: state.favorite ? "heart.fill" : "heart", active: state.favorite)
            Spacer()
            ControlButton(action: "toggle", icon: state.playing ? "pause.fill" : "play.fill", active: false)
            Spacer()
            ControlButton(action: "next", icon: "forward.fill", active: false)
            Spacer()
            ControlButton(action: "repeat", icon: state.repeatMode == "one" ? "repeat.1" : "repeat",
                          active: state.repeatMode != "off")
        }
    }
}

struct ControlButton: View {
    let action: String
    let icon: String
    let active: Bool

    var body: some View {
        Button(intent: MusicControlIntent(action: action)) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(active ? .pink : .white)
                .frame(width: 38, height: 34)
        }
        .buttonStyle(.plain)
    }
}
