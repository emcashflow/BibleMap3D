//
//  Premium_YearlyLiveActivity.swift
//  Premium-Yearly
//
//  Created by Agent 00 on 7/9/26.
//

import ActivityKit
import WidgetKit
import SwiftUI

struct Premium_YearlyAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        // Dynamic stateful properties about your activity go here!
        var emoji: String
    }

    // Fixed non-changing properties about your activity go here!
    var name: String
}

struct Premium_YearlyLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: Premium_YearlyAttributes.self) { context in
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

extension Premium_YearlyAttributes {
    fileprivate static var preview: Premium_YearlyAttributes {
        Premium_YearlyAttributes(name: "World")
    }
}

extension Premium_YearlyAttributes.ContentState {
    fileprivate static var smiley: Premium_YearlyAttributes.ContentState {
        Premium_YearlyAttributes.ContentState(emoji: "😀")
     }
     
     fileprivate static var starEyes: Premium_YearlyAttributes.ContentState {
         Premium_YearlyAttributes.ContentState(emoji: "🤩")
     }
}

#Preview("Notification", as: .content, using: Premium_YearlyAttributes.preview) {
   Premium_YearlyLiveActivity()
} contentStates: {
    Premium_YearlyAttributes.ContentState.smiley
    Premium_YearlyAttributes.ContentState.starEyes
}
