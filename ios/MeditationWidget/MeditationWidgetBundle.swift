//
//  MeditationWidgetBundle.swift
//  MeditationWidget
//

import WidgetKit
import SwiftUI

@main
struct MeditationWidgetBundle: WidgetBundle {
    @WidgetBundleBuilder
    var body: some Widget {
        MeditationEndAtWidget()    // default (first in list = shown by default in picker)
        Meditation1HWidget()
        Meditation15mWidget()
        Meditation30mWidget()
        Meditation1_5HWidget()
        Meditation2HWidget()
        Meditation2_5HWidget()
        Meditation3HWidget()
        Meditation3_5HWidget()
        Meditation4HWidget()
        MeditationUnlimitedWidget()
        #if canImport(ActivityKit)
        if #available(iOS 16.2, *) {
            MeditationLiveActivity()
        }
        #endif
    }
}