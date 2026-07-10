//
//  Premium_LifetimeLiveActivity.swift
//  Premium-Lifetime
//
//  Created by Agent 00 on 7/9/26.
//

import ActivityKit
import WidgetKit
import SwiftUI

struct Premium_LifetimeAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        // Dynamic stateful properties about your activity go here!
        var emoji: String
    }

    // Fixed non-changing properties about your activity go here!
    var name: String
}

struct Premium_LifetimeLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: Premium_LifetimeAttributes.self) { context in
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

extension Premium_LifetimeAttributes {
    fileprivate static var preview: Premium_LifetimeAttributes {
        Premium_LifetimeAttributes(name: "World")
    }
}

extension Premium_LifetimeAttributes.ContentState {
    fileprivate static var smiley: Premium_LifetimeAttributes.ContentState {
        Premium_LifetimeAttributes.ContentState(emoji: "😀")
     }
     
     fileprivate static var starEyes: Premium_LifetimeAttributes.ContentState {
         Premium_LifetimeAttributes.ContentState(emoji: "🤩")
     }
}

#Preview("Notification", as: .content, using: Premium_LifetimeAttributes.preview) {
   Premium_LifetimeLiveActivity()
} contentStates: {
    Premium_LifetimeAttributes.ContentState.smiley
    Premium_LifetimeAttributes.ContentState.starEyes
}
