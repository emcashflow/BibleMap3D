//
//  Premium_MonthlyLiveActivity.swift
//  Premium-Monthly
//
//  Created by Agent 00 on 7/9/26.
//

import ActivityKit
import WidgetKit
import SwiftUI

struct Premium_MonthlyAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        // Dynamic stateful properties about your activity go here!
        var emoji: String
    }

    // Fixed non-changing properties about your activity go here!
    var name: String
}

struct Premium_MonthlyLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: Premium_MonthlyAttributes.self) { context in
            // Lock screen/banner UI goes here
            VStack {
                Text("Hello \(context.state.emoji)")
            }
            .activityBackgroundTint(Color.cyan)
            .activitySystemActionForegroundColor(Color.black)

        } dynamicIsland: { context in
            DynamicIsland {
                // Expanded UI goes here.  Compose the expanded UI through
                // various regions, like leading/trailing/center/bottom
                DynamicIslandExpandedRegion(.leading) {
                    Text("Leading")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("Trailing")
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("Bottom \(context.state.emoji)")
                    // more content
                }
            } compactLeading: {
                Text("L")
            } compactTrailing: {
                Text("T \(context.state.emoji)")
            } minimal: {
                Text(context.state.emoji)
            }
            .widgetURL(URL(string: "http://www.apple.com"))
            .keylineTint(Color.red)
        }
    }
}

extension Premium_MonthlyAttributes {
    fileprivate static var preview: Premium_MonthlyAttributes {
        Premium_MonthlyAttributes(name: "World")
    }
}

extension Premium_MonthlyAttributes.ContentState {
    fileprivate static var smiley: Premium_MonthlyAttributes.ContentState {
        Premium_MonthlyAttributes.ContentState(emoji: "😀")
     }
     
     fileprivate static var starEyes: Premium_MonthlyAttributes.ContentState {
         Premium_MonthlyAttributes.ContentState(emoji: "🤩")
     }
}

#Preview("Notification", as: .content, using: Premium_MonthlyAttributes.preview) {
   Premium_MonthlyLiveActivity()
} contentStates: {
    Premium_MonthlyAttributes.ContentState.smiley
    Premium_MonthlyAttributes.ContentState.starEyes
}
