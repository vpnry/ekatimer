//
//  MeditationLiveActivity.swift
//  MeditationWidget
//

import SwiftUI
import WidgetKit

#if canImport(ActivityKit)
import ActivityKit

@available(iOS 16.2, *)
struct MeditationActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var isPaused: Bool
        var isUnlimited: Bool
        var startDate: Date
        var endDate: Date?
        var pausedDisplayTime: String
        var title: String
        var subtitle: String
        var intention: String?
    }

    var sessionId: String
}

@available(iOS 16.2, *)
struct MeditationLiveActivity: Widget {
    private let brandTeal = Color(red: 0.22, green: 0.46, blue: 0.39)
    private let sageAccent = Color(red: 0.46, green: 0.78, blue: 0.70)
    private let lockScreenTint = Color(red: 0.08, green: 0.14, blue: 0.13)
    private let activeURL = URL(string: "ekatimer://active")

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MeditationActivityAttributes.self) { context in
            lockScreenView(state: context.state)
                .widgetURL(activeURL)
                .activityBackgroundTint(lockScreenTint.opacity(0.92))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ZStack {
                        Circle()
                            .fill(brandTeal.opacity(0.35))
                            .frame(width: 34, height: 34)
                        Image(systemName: context.state.isPaused ? "pause.fill" : "leaf.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(sageAccent)
                    }
                    .padding(.leading, 4)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    liveTimerText(state: context.state, fontSize: 22, weight: .medium)
                        .foregroundColor(.white)
                        .frame(maxWidth: 108, alignment: .trailing)
                        .padding(.trailing, 4)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(primaryHeadline(for: context.state))
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            if !context.state.subtitle.isEmpty {
                                Text(context.state.subtitle)
                                    .font(.system(size: 12, weight: .regular, design: .rounded))
                                    .foregroundColor(.white.opacity(0.72))
                                    .lineLimit(1)
                            }
                        }

                        if !context.state.isPaused,
                           !context.state.isUnlimited,
                           let endDate = context.state.endDate,
                           endDate > context.state.startDate {
                            ProgressView(
                                timerInterval: context.state.startDate...endDate,
                                countsDown: false
                            ) {
                                EmptyView()
                            } currentValueLabel: {
                                EmptyView()
                            }
                            .tint(sageAccent)
                            .progressViewStyle(.linear)
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                }
            } compactLeading: {
                Image(systemName: context.state.isPaused ? "pause.fill" : "leaf.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(sageAccent)
                    .padding(.leading, 2)
            } compactTrailing: {
                liveTimerText(state: context.state, fontSize: 13, weight: .semibold)
                    .foregroundColor(context.state.isPaused ? .white.opacity(0.7) : sageAccent)
                    .frame(maxWidth: 64, alignment: .trailing)
                    .padding(.trailing, 2)
            } minimal: {
                Image(systemName: context.state.isPaused ? "pause.fill" : "leaf.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(sageAccent)
            }
            .widgetURL(activeURL)
            .keylineTint(sageAccent)
        }
    }

    @ViewBuilder
    private func lockScreenView(state: MeditationActivityAttributes.ContentState) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(brandTeal.opacity(0.4))
                        .frame(width: 40, height: 40)
                    Image(systemName: state.isPaused ? "pause.fill" : "leaf.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(sageAccent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(primaryHeadline(for: state))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    if let secondary = secondarySubtitle(for: state) {
                        Text(secondary)
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundColor(.white.opacity(0.72))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                liveTimerText(state: state, fontSize: 28, weight: .light)
                    .foregroundColor(state.isPaused ? .white.opacity(0.78) : .white)
                    .frame(maxWidth: 124, alignment: .trailing)
            }

            if !state.isPaused,
               !state.isUnlimited,
               let endDate = state.endDate,
               endDate > state.startDate {
                ProgressView(
                    timerInterval: state.startDate...endDate,
                    countsDown: false
                ) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(sageAccent)
                .progressViewStyle(.linear)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func primaryHeadline(for state: MeditationActivityAttributes.ContentState) -> String {
        if let intention = state.intention?.trimmingCharacters(in: .whitespacesAndNewlines),
           !intention.isEmpty {
            return intention
        }
        return state.title
    }

    private func secondarySubtitle(for state: MeditationActivityAttributes.ContentState) -> String? {
        let hasIntention = !(state.intention?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        if hasIntention {
            if !state.subtitle.isEmpty {
                return "\(state.title) · \(state.subtitle)"
            }
            return state.title
        }
        return state.subtitle.isEmpty ? nil : state.subtitle
    }

    @ViewBuilder
    private func liveTimerText(
        state: MeditationActivityAttributes.ContentState,
        fontSize: CGFloat,
        weight: Font.Weight
    ) -> some View {
        Group {
            if state.isPaused {
                Text(state.pausedDisplayTime)
            } else if !state.isUnlimited,
                      let endDate = state.endDate,
                      endDate > state.startDate {
                Text(timerInterval: state.startDate...endDate, countsDown: true)
            } else {
                Text(state.startDate, style: .timer)
            }
        }
        .font(.system(size: fontSize, weight: weight, design: .rounded))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.72)
        .multilineTextAlignment(.trailing)
    }
}
#endif
